//
//  SampleCapture.swift
//  Sample module: Drives scripted indicator captures.
//

import AppKit
import Observation

/// Capture mode — `Super Yap Sample -capture <scenario>` puts the REAL
/// indicator on a wallpaper backdrop in one scripted state so
/// `scripts/capture-ui.sh` can record ground-truth screenshots and
/// loops (decision 0007).
@MainActor
enum SampleCaptureScenario: String, CaseIterable {

    case liveWords = "live-words"
    case liveWordsOpening = "live-words-opening"
    case waveform
    case particles
    case hover
    case working
    case pasted
    case copied
    case secureInput = "secure-input"
    case tooShort = "too-short"
    case noPermission = "no-permission"
    case error
    case shortError = "short-error"
    case targetChanged = "target-changed"

    /// The scenario named on the command line, if any.
    static var requested: SampleCaptureScenario? {
        let arguments = CommandLine.arguments
        guard let flag = arguments.firstIndex(of: "-capture"),
              arguments.indices.contains(flag + 1)
        else { return nil }
        return SampleCaptureScenario(rawValue: arguments[flag + 1])
    }

    var style: IndicatorStyle {
        switch self {
        case .waveform: .waveform
        case .particles: .particles
        default: .liveWords
        }
    }

    var state: DictationState {
        switch self {
        case .liveWords, .liveWordsOpening, .waveform, .particles, .hover: .listening
        case .working: .working
        case .pasted: .pasted(wordCount: 12)
        case .copied: .copied
        case .secureInput: .secureInput
        case .tooShort: .tooShort
        case .noPermission: .noPermission
        case .error: .error(message: "The model could not be loaded")
        case .shortError: .error(message: "No audio captured")
        case .targetChanged:
            .error(message: String(localized: "Paste target changed. Copy the text from History."))
        }
    }

}

/// Scripted `DictationCoordinating` — deterministic state, levels, and
/// live words for captures.
@MainActor @Observable
final class ScriptedDictation: DictationCoordinating {

    var state: DictationState = .idle
    var previewCommitted = ""
    var previewInterim = ""
    var elapsed: Duration = .seconds(4)
    var levelSamples: [LevelSample] = []
    var targetApp: FrontmostApp? = FrontmostApp(
        bundleID: "com.apple.TextEdit",
        name: "TextEdit",
        icon: NSWorkspace.shared.icon(forFile: "/System/Applications/TextEdit.app")
    )

    /// Cleanup hook — the capture harness quits through this when a
    /// notice is dismissed; unused in the interactive sample.
    var onDismiss: (() -> Void)?

    func start() {}
    func requestStop() {}
    func requestCancel() {}
    func transcribeKept(id _: UUID) async -> Bool {
        false
    }

    /// A capture-mode dismiss ends the run: the scripted state goes
    /// idle, then the harness tears down the panel and quits.
    func dismiss() {
        state = .idle
        onDismiss?()
    }

}

/// Runs one capture scenario: backdrop, real indicator, script loop,
/// and a geometry file for the capture script.
@MainActor
final class SampleCaptureRun {

    /// The live-words cycle: two phrases, then quiet long enough for
    /// the tape's line to return. Each word appears at its time and
    /// turns solid 0.9 s later.
    private static let phrase = "This is a sample sentence. Here is another one."
        .split(separator: " ").map(String.init)
    private static let wordTimes: [Double] = [0, 0.3, 0.6, 0.9, 2.0, 2.3, 2.6, 2.9, 3.2]
    /// Loop periods — Live words cycles through its phrase-and-quiet
    /// script, the other styles through the level envelope.
    static let wordsPeriod = 10.0
    static let levelsPeriod = 9.0

    private let scenario: SampleCaptureScenario
    private let settings = SampleSettings()
    private let dictation = ScriptedDictation()
    private var indicator: IndicatorController?
    private var backdrop: NSWindow?
    private var timer: Timer?
    /// Wall-clock origin of the script — the capture script cuts
    /// seamless 9 s loops against it.
    private let origin = Date()
    private var clock: Double {
        Date().timeIntervalSince(origin)
    }

    init(scenario: SampleCaptureScenario) {
        self.scenario = scenario
    }

    func start() {
        settings.indicatorPlacement = .bottom
        settings.indicatorStyle = scenario.style
        let indicator = IndicatorController(
            dictation: dictation,
            settings: settings,
            reduceMotion: SampleReduceMotion(),
            onOpenSettings: {},
            forceFallbackMaterial: CommandLine.arguments.contains("-fallback"),
            previewAsKeyWindow: CommandLine.arguments.contains("-key")
        )
        self.indicator = indicator
        indicator.start()
        dictation.state = scenario.state
        indicator.viewModel.hovered = scenario == .hover
        // A notice click (tile × or body) ends the capture cleanly.
        dictation.onDismiss = { [weak self] in
            MainActor.assumeIsolated { self?.finish() }
        }
        // The script loop only runs where live words/levels move —
        // notice and result scenarios stay frozen for the screenshot.
        if scenario.state == .listening {
            timer = Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
        }
        // Let the spring-in settle, then publish the geometry.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            MainActor.assumeIsolated { self?.publishGeometry() }
        }
        // Failsafe — a frozen notice must not outlive the capture run;
        // well past the loop recorder's 26 s window.
        DispatchQueue.main.asyncAfter(deadline: .now() + 45) { [weak self] in
            MainActor.assumeIsolated { self?.finish() }
        }
    }

    /// Ends the capture: stop the script, hide the indicator and the
    /// backdrop, then quit so no capture process lingers.
    func finish() {
        timer?.invalidate()
        timer = nil
        indicator?.stop()
        backdrop?.orderOut(nil)
        NSApp.terminate(nil)
    }

    // MARK: - script

    private func tick() {
        guard dictation.state == .listening else { return }
        let level = scenario.style == .liveWords
            ? Self.phraseLevel(at: clock)
            : Self.speechLevel(at: clock)
        dictation.levelSamples.append(LevelSample(time: clock, level: level))
        if dictation.levelSamples.count > 200 {
            dictation.levelSamples.removeFirst(dictation.levelSamples.count - 200)
        }
        let period = scenario.style == .liveWords ? Self.wordsPeriod : Self.levelsPeriod
        dictation.elapsed = .seconds(4 + Int(clock.truncatingRemainder(dividingBy: period)))
        if scenario.style == .liveWords {
            updateWords()
        }
    }

    /// Syllable bursts inside 2.4 s phrases with 0.6 s pauses.
    private static func speechLevel(at time: Double) -> Float {
        let phrase = time.truncatingRemainder(dividingBy: 3.0)
        guard phrase < 2.4 else { return 0.02 }
        let syllable = max(0, sin(time * 2 * .pi * 4))
        let swell = 0.55 + 0.45 * sin(time * 2 * .pi / 4.5)
        return Float(min(1, 0.08 + syllable * syllable * swell * 0.85))
    }

    /// Speech while a phrase is being said, near-silence otherwise.
    private static func phraseLevel(at time: Double) -> Float {
        let cycle = time.truncatingRemainder(dividingBy: wordsPeriod)
        let speaking = cycle < 1.2 || (cycle >= 2.0 && cycle < 3.5)
        return speaking ? speechLevel(at: time) : 0.02
    }

    /// The phrase repeats every cycle; earlier cycles stay committed so
    /// the transcript (and the tape's gaps) grow like a real session.
    /// `live-words-opening` holds quiet past the spring-in so the first
    /// word's freeze is visible on review.
    private func updateWords() {
        let startDelay = scenario == .liveWordsOpening ? 0.8 : 0
        let elapsed = max(0, clock - startDelay)
        guard clock >= startDelay else { return }
        let cycles = Int(elapsed / Self.wordsPeriod)
        let time = elapsed.truncatingRemainder(dividingBy: Self.wordsPeriod)
        let earlier = (0 ..< cycles).flatMap { _ in Self.phrase }
        let spoken = Self.wordTimes.filter { $0 <= time }.count
        let solid = Self.wordTimes.filter { $0 <= time - 0.9 }.count
        dictation.previewCommitted = (earlier + Self.phrase.prefix(solid)).joined(separator: " ")
        dictation.previewInterim = Self.phrase[solid ..< spoken].joined(separator: " ")
    }

    // MARK: - backdrop + geometry

    private func publishGeometry() {
        guard let panel = NSApp.windows.first(where: { $0 is IndicatorPanel }),
              let screen = panel.screen ?? NSScreen.main
        else { return }
        let pill = panel.frame
        // Covers the Dock too (`.mainMenu` sits above the Dock level),
        // so crops around the pill show only wallpaper.
        let backdropFrame = NSRect(
            x: pill.midX - 300, y: screen.frame.minY, width: 600, height: 360
        )
        showBackdrop(frame: backdropFrame)
        let topLeftY = screen.frame.maxY - pill.maxY
        // Safe release-video crop: around the pill, inside the
        // synthetic backdrop (capture clips never show other apps).
        let recording = pill.insetBy(dx: -24, dy: -20)
            .intersection(backdropFrame).intersection(screen.frame)
        let geometry: [String: Double] = [
            "x": pill.minX, "y": topLeftY, "w": pill.width, "h": pill.height,
            "scale": screen.backingScaleFactor,
            "origin": origin.timeIntervalSince1970,
            "period": scenario.style == .liveWords ? Self.wordsPeriod : Self.levelsPeriod,
            "window": Double(panel.windowNumber),
            "recordX": recording.minX,
            "recordY": screen.frame.maxY - recording.maxY,
            "recordWidth": recording.width, "recordHeight": recording.height,
            "primaryDisplay": screen == NSScreen.screens.first ? 1 : 0
        ]
        if let data = try? JSONSerialization.data(withJSONObject: geometry) {
            let path = ProcessInfo.processInfo.environment["SY_CAPTURE_METADATA"] ?? "/tmp/sy-capture.json"
            try? data.write(to: URL(fileURLWithPath: path), options: .atomic)
        }
    }

    private func showBackdrop(frame: NSRect) {
        let window = NSWindow(
            contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false
        )
        window.level = .mainMenu
        window.isOpaque = true
        window.hasShadow = false
        window.ignoresMouseEvents = true
        let image = NSImageView(frame: NSRect(origin: .zero, size: frame.size))
        image.image = Self.wallpaper(size: frame.size)
        image.imageScaling = .scaleAxesIndependently
        window.contentView = image
        window.orderFrontRegardless()
        backdrop = window
    }

    /// A soft macOS-style wallpaper: deep blue → violet with a warm glow.
    static func wallpaper(size: NSSize) -> NSImage {
        NSImage(size: size, flipped: false) { rect in
            let base = NSGradient(colors: [
                NSColor(srgbRed: 0.10, green: 0.20, blue: 0.48, alpha: 1),
                NSColor(srgbRed: 0.30, green: 0.22, blue: 0.62, alpha: 1),
                NSColor(srgbRed: 0.62, green: 0.32, blue: 0.58, alpha: 1)
            ])
            base?.draw(in: rect, angle: -25)
            let glow = NSGradient(colors: [
                NSColor(srgbRed: 1, green: 0.72, blue: 0.55, alpha: 0.35),
                NSColor(srgbRed: 1, green: 0.72, blue: 0.55, alpha: 0)
            ])
            glow?.draw(
                fromCenter: NSPoint(x: rect.maxX * 0.78, y: rect.minY), radius: 0,
                toCenter: NSPoint(x: rect.maxX * 0.78, y: rect.minY), radius: rect.width * 0.6,
                options: []
            )
            return true
        }
    }

}
