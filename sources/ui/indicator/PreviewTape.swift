//
//  PreviewTape.swift
//  Indicator module: The live-words tape — transcript plus the quiet line between words.
//

import AppKit

/// The live-words tape (`docs/ui.md` "Live transcript preview"): the
/// transcript plus the quiet stretches between its words. Quiet draws
/// as a dull dotted line that grows from the head at the tail's speed,
/// so silence visibly carries the words left; words always land at the
/// head.
///
/// - The session opens with the zone already full of line (nothing
///   spoken yet); the first words push it off to the left.
/// - After `quietThreshold` without a new word the line grows again
///   from the head; the next word closes it, leaving a fixed stretch of
///   line between the two phrases that scrolls away with the text.
///
/// Pure value type — the panel feeds it the full preview string and the
/// display-link clock each frame.
struct PreviewTape: Equatable {

    /// One stretch of line, anchored after `offset` characters of the
    /// preview string.
    struct Gap: Equatable {

        /// UTF-16 units of the preview string before the gap.
        var offset: Int
        /// Drawn width in points — `travel` capped at `maxGapWidth`.
        var width: CGFloat
        /// How far the line has run in points, uncapped. The dots ride
        /// on it, so a stretch that has hit the width cap still moves.
        var travel: CGFloat

        /// Where the first dot sits inside a strip of `innerWidth`
        /// (the gap less `inset` on both sides) at `pitch`: the offset
        /// that keeps every dot `travel` points behind the gap's right
        /// edge, modulo the pitch. Uncapped this is zero — the dots sit
        /// as if anchored to the left edge — and past the cap it walks
        /// left with the travel.
        func dotPhase(innerWidth: CGFloat, inset: CGFloat, pitch: CGFloat) -> CGFloat {
            let phase = (innerWidth + inset * 2 - travel).truncatingRemainder(dividingBy: pitch)
            return phase < 0 ? phase + pitch : phase
        }

    }

    /// Seconds without a new word before the line returns.
    static let quietThreshold: Double = 3
    /// Growth speed — the waveform tail's scroll speed, so both styles
    /// share one sense of time.
    static let speed: CGFloat = DockLayout.tailSpeed
    /// Widest a gap ever draws — beyond the zone it only costs work.
    static let maxGapWidth: CGFloat = 600
    /// Closed gaps kept — older ones are far off the left edge.
    static let maxGaps = 16

    /// Closed gaps, oldest first.
    private(set) var gaps: [Gap] = []
    /// The gap still growing at the head, if any.
    private(set) var openGap: Gap?
    /// When the open gap's growth is measured from.
    private var openedAt: Double
    /// The open gap's travel at `openedAt`.
    private var openBase: CGFloat
    /// The most words ever seen — only words beyond it are new, so a
    /// revision that drops a word and restores it never reads as
    /// speech (it would freeze the line mid-pause).
    private var wordHighWater = 0
    /// When the last new word landed.
    private var lastWordAt: Double

    /// A fresh session at `now` with the zone pre-filled to `fill`
    /// points of line — the "nothing spoken yet" state.
    init(now: Double, fill: CGFloat) {
        openGap = Gap(offset: 0, width: fill, travel: fill)
        openedAt = now
        openBase = fill
        lastWordAt = now
    }

    /// One frame: new words close the open gap; enough quiet opens one
    /// at the end of the text; the open gap grows with the clock.
    mutating func update(text: String, now: Double) {
        let words = Self.wordCount(text)
        if words > wordHighWater {
            wordHighWater = words
            lastWordAt = now
            // The line freezes at the incoming word's time — closing
            // before this growth would drop the last tick of travel.
            growOpenGap(now: now)
            closeOpenGap()
        }
        if openGap == nil, now - lastWordAt >= Self.quietThreshold {
            openGap = Gap(offset: text.utf16.count, width: 0, travel: 0)
            openedAt = lastWordAt + Self.quietThreshold
            openBase = 0
        }
        growOpenGap(now: now)
        // A revision can shorten the text — no gap points past its end.
        let length = text.utf16.count
        for index in gaps.indices where gaps[index].offset > length {
            gaps[index].offset = length
        }
        if let offset = openGap?.offset, offset > length {
            openGap?.offset = length
        }
    }

    // MARK: - Private helpers

    /// The open gap's travel and drawn width at `now`.
    private mutating func growOpenGap(now: Double) {
        guard openGap != nil else { return }
        let travel = openBase + CGFloat(max(0, now - openedAt)) * Self.speed
        openGap?.travel = travel
        openGap?.width = min(Self.maxGapWidth, travel)
    }

    private mutating func closeOpenGap() {
        guard let gap = openGap else { return }
        openGap = nil
        gaps.append(gap)
        if gaps.count > Self.maxGaps {
            gaps.removeFirst(gaps.count - Self.maxGaps)
        }
    }

    /// Whitespace-separated words with at least one letter or digit.
    static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: \.isWhitespace)
            .filter { $0.contains { $0.isLetter || $0.isNumber } }
            .count
    }

    /// UTF-16 `offset` moved back to the start of the word it falls
    /// inside, so a revised transcript never splits a word around a
    /// gap. An offset at a word's end (before a space) stays put.
    static func wordBoundary(in text: String, at offset: Int) -> Int {
        let units = Array(text.utf16)
        guard offset > 0, offset < units.count else { return min(max(offset, 0), units.count) }
        guard isSpace(units[offset]) == false else { return offset }
        var index = offset
        while index > 0, isSpace(units[index - 1]) == false {
            index -= 1
        }
        return index
    }

    /// A UTF-16 unit that separates words.
    static func isSpace(_ unit: UInt16) -> Bool {
        unit == 0x20 || unit == 0x0A || unit == 0x09 || unit == 0xA0
    }

}

/// Shows a `PreviewTape` right-pinned in the preview clip: two-tone text
/// runs separated by stretches of dull dotted line, newest at the right
/// edge. Each run is rendered once into its own layer and each gap is a
/// replicated dot strip; frames only move layers, so the tape glides at
/// sub-pixel precision instead of redrawing text snapped to whole pixels.
final class PreviewTapeView: NSView {

    /// Dot pitch and size — the waveform's silent-slot dots, a touch
    /// larger so the line reads as a line.
    private static let pitch: CGFloat = 4
    private static let dotDiameter: CGFloat = 1.3
    /// Breathing room between a word and the line.
    private static let inset: CGFloat = 4
    private static let lineColor = DockLayout.coolColor(age: 0.55, alpha: 0.5)

    /// UTF-16 units of the newest text that render (~2,000 pt of type).
    private static let renderedTail = 400

    /// The full two-tone preview string (`IndicatorPanel.previewText`).
    private var text = NSAttributedString()
    /// Staged text published by `advance(now:)` — a publication never
    /// draws a frame split between the old words and the new gaps.
    private var pendingText: NSAttributedString?
    /// The tape model — updated per frame by `advance(now:)`.
    private(set) var tape = PreviewTape(now: 0, fill: 0)
    /// Text runs between gaps, cached until the text or the closed
    /// gaps change — frames only move their layers.
    private var runs: [(text: NSAttributedString, size: NSSize)] = []
    private var runsGaps: [PreviewTape.Gap] = []
    /// One layer per run, one dot strip per closed gap, and the open
    /// gap's strip.
    private var runLayers: [CALayer] = []
    private var gapLayers: [CAReplicatorLayer] = []
    private let openGapLayer = PreviewTapeView.makeDotStrip()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(openGapLayer)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override var isFlipped: Bool {
        false
    }

    /// Starts a session: the zone pre-filled with line.
    func reset(now: Double, fill: CGFloat) {
        tape = PreviewTape(now: now, fill: fill)
        text = NSAttributedString()
        pendingText = nil
        setAccessibilityValue("")
        rebuildRuns()
        layoutTape()
    }

    /// New transcript text. The tape itself advances only on display
    /// frames (`advance`), so motion has one clock: a text update never
    /// moves the line ahead of the next frame's time.
    func setText(_ newText: NSAttributedString) {
        pendingText = newText == text ? nil : newText
    }

    /// One display frame at its presentation time — new words close
    /// the open gap, quiet grows it. Any staged text publishes
    /// atomically with this frame's gap update.
    func advance(now: Double) {
        let textChanged = pendingText != nil
        if let pendingText {
            text = pendingText
            self.pendingText = nil
            setAccessibilityValue(text.string)
        }
        tape.update(text: text.string, now: now)
        if textChanged || tape.gaps != runsGaps {
            rebuildRuns()
        }
        layoutTape()
    }

    override func layout() {
        super.layout()
        layoutTape()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        rebuildRuns()
        layoutTape()
    }

    // MARK: - Private helpers

    /// Places every layer right to left: open gap, then runs and the
    /// closed gaps between them. No implicit animations — the display
    /// link is the animation.
    private func layoutTape() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        var right = bounds.maxX
        openGapLayer.isHidden = tape.openGap == nil
        if let open = tape.openGap {
            place(openGapLayer, gap: open, right: right)
            right -= open.width
        }
        for index in runs.indices.reversed() {
            let run = runs[index]
            runLayers[index].frame = NSRect(
                x: right - run.size.width,
                y: ((bounds.height - run.size.height) / 2).rounded(.down),
                width: run.size.width, height: run.size.height
            )
            right -= run.size.width
            if index > 0 {
                let gap = runsGaps[index - 1]
                place(gapLayers[index - 1], gap: gap, right: right)
                right -= gap.width
            }
        }
        CATransaction.commit()
    }

    /// Frames a dot strip inside its gap, inset from the words on both
    /// sides, and sets the dots' phase from the gap's travel: every dot
    /// keeps its distance behind the gap's right edge, so a growing gap
    /// carries them left like a conveyor, and a gap that has hit the
    /// width cap keeps carrying them.
    private func place(_ strip: CAReplicatorLayer, gap: PreviewTape.Gap, right: CGFloat) {
        let width = max(0, gap.width - Self.inset * 2)
        strip.frame = NSRect(
            x: right - gap.width + Self.inset, y: bounds.midY - Self.dotDiameter / 2,
            width: width, height: Self.dotDiameter
        )
        strip.sublayers?.first?.frame.origin.x = gap.dotPhase(
            innerWidth: width, inset: Self.inset, pitch: Self.pitch
        )
    }

    /// Splits the text at the closed gaps' word boundaries (UTF-16) and
    /// renders each run into its layer once. Only the last
    /// `renderedTail` units render — far wider than the zone — so a long
    /// take never grows a run's image without bound.
    private func rebuildRuns() {
        runsGaps = tape.gaps
        let string = text.string
        let skipped = PreviewTape.wordBoundary(in: string, at: max(0, text.length - Self.renderedTail))
        var cuts = runsGaps.map { max(skipped, PreviewTape.wordBoundary(in: string, at: $0.offset)) }
        for index in cuts.indices.dropFirst() where cuts[index] < cuts[index - 1] {
            cuts[index] = cuts[index - 1]
        }
        var start = skipped
        runs = (cuts + [text.length]).map { end in
            let slice = Self.trimmed(text.attributedSubstring(
                from: NSRange(location: start, length: end - start)
            ))
            start = end
            guard slice.length > 0 else { return (slice, .zero) }
            let size = slice.size()
            return (slice, NSSize(width: ceil(size.width), height: ceil(size.height)))
        }
        let scale = window?.backingScaleFactor ?? 2
        runLayers.forEach { $0.removeFromSuperlayer() }
        runLayers = runs.map { run in
            let runLayer = CALayer()
            runLayer.contentsScale = scale
            if run.size.width > 0 {
                runLayer.contents = NSImage(size: run.size, flipped: false) { _ in
                    run.text.draw(at: .zero)
                    return true
                }.layerContents(forContentsScale: scale)
            }
            layer?.addSublayer(runLayer)
            return runLayer
        }
        while gapLayers.count < runsGaps.count {
            let strip = Self.makeDotStrip()
            layer?.addSublayer(strip)
            gapLayers.append(strip)
        }
        while gapLayers.count > runsGaps.count {
            gapLayers.removeLast().removeFromSuperlayer()
        }
    }

    /// A clipped row of dots at the tape's pitch, wide enough for the
    /// widest gap.
    private static func makeDotStrip() -> CAReplicatorLayer {
        let dot = CALayer()
        dot.frame = CGRect(x: 0, y: 0, width: dotDiameter, height: dotDiameter)
        dot.cornerRadius = dotDiameter / 2
        dot.backgroundColor = lineColor.cgColor
        let strip = CAReplicatorLayer()
        strip.addSublayer(dot)
        strip.instanceCount = Int(PreviewTape.maxGapWidth / pitch) + 2
        strip.instanceTransform = CATransform3DMakeTranslation(pitch, 0, 0)
        strip.masksToBounds = true
        return strip
    }

    /// `slice` without leading or trailing whitespace.
    private static func trimmed(_ slice: NSAttributedString) -> NSAttributedString {
        let units = slice.string as NSString
        var lower = 0, upper = units.length
        while lower < upper, PreviewTape.isSpace(units.character(at: lower)) {
            lower += 1
        }
        while upper > lower, PreviewTape.isSpace(units.character(at: upper - 1)) {
            upper -= 1
        }
        return slice.attributedSubstring(from: NSRange(location: lower, length: upper - lower))
    }

}
