//
//  IndicatorPickers.swift
//  Main window module: Visual Placement and Style cards for the recording indicator.
//

import AVFoundation
import SwiftUI

/// "Recording indicator position" — three visual cards in the System
/// Settings Appearance idiom (`docs/ui.md` "Settings · Recording
/// indicator").
struct IndicatorPlacementPicker: View {

    @Binding var placement: IndicatorPlacement

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ForEach(IndicatorPlacement.allCases, id: \.self) { option in
                IndicatorOptionCard(
                    title: option.title, group: "Placement",
                    selected: placement == option
                ) {
                    placement = option
                } thumbnail: {
                    PlacementThumbnail(placement: option)
                }
            }
        }
        .padding(.vertical, 4)
    }

}

/// "Recording indicator style" — three visual cards, dimmed and
/// disabled while the placement is Hidden.
struct IndicatorStylePicker: View {

    @Binding var placement: IndicatorPlacement
    @Binding var style: IndicatorStyle

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ForEach(IndicatorStyle.allCases, id: \.self) { option in
                IndicatorOptionCard(
                    title: option.title, group: "Style",
                    selected: style == option
                ) {
                    style = option
                } thumbnail: {
                    StyleThumbnail(style: option, playing: placement != .hidden)
                }
            }
        }
        .padding(.vertical, 4)
        .disabled(placement == .hidden)
        .opacity(placement == .hidden ? 0.45 : 1)
    }

}

/// One selectable card: thumbnail with an accent ring when selected,
/// label underneath.
struct IndicatorOptionCard<Thumbnail: View>: View {

    /// Thumbnail aspect — 16:10; three cards share the row's width.
    static var aspect: CGFloat {
        1.6
    }

    let title: String
    let group: String
    let selected: Bool
    let action: () -> Void
    @ViewBuilder let thumbnail: () -> Thumbnail

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Color.clear
                    .aspectRatio(Self.aspect, contentMode: .fit)
                    .overlay { thumbnail() }
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(.separator, lineWidth: 0.5)
                    }
                    .padding(3)
                    .overlay {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(Color.accentColor, lineWidth: 2.5)
                            .opacity(selected ? 1 : 0)
                    }
                Text(title)
                    .font(.callout)
                    .foregroundStyle(selected ? .primary : .secondary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointingHand()
        .accessibilityLabel("\(group), \(title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

}

/// A Mac screen silhouette — bezel, notch, wallpaper, menu bar, a faint
/// window, and the Dock — with a miniature pill where `placement` puts
/// it. Hidden leaves only the menu-bar mark, ringed.
struct PlacementThumbnail: View {

    let placement: IndicatorPlacement

    var body: some View {
        ZStack {
            Color(white: 0.11)
            screen.padding(4)
        }
        .accessibilityHidden(true)
    }

    private var screen: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: .top) {
                Wallpaper()
                // A faint app window, off-center like a real desktop.
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(.white.opacity(0.14))
                    .overlay(alignment: .top) {
                        Rectangle().fill(.white.opacity(0.10)).frame(height: 5)
                    }
                    .frame(width: size.width * 0.5, height: size.height * 0.46)
                    .offset(x: -size.width * 0.12, y: size.height * 0.24)
                menuBar
                // The notch.
                UnevenRoundedRectangle(bottomLeadingRadius: 2.5, bottomTrailingRadius: 2.5)
                    .fill(.black)
                    .frame(width: size.width * 0.15, height: 6)
                if placement == .top {
                    MiniPill().offset(y: 10)
                }
                dock(size)
                if placement == .bottom {
                    MiniPill().offset(y: size.height - 21)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        }
    }

    private var menuBar: some View {
        HStack(spacing: 3) {
            Image(systemName: "apple.logo").font(.system(size: 4.5))
            Capsule().frame(width: 9, height: 1.6)
            Capsule().frame(width: 7, height: 1.6)
            Spacer()
            Image(systemName: "waveform")
                .font(.system(size: 4.5, weight: .bold))
                .padding(1.5)
                .overlay {
                    Circle()
                        .strokeBorder(Color.accentColor, lineWidth: 1)
                        .opacity(placement == .hidden ? 1 : 0)
                }
            Capsule().frame(width: 6, height: 1.6)
            Capsule().frame(width: 10, height: 1.6)
        }
        .foregroundStyle(.white.opacity(0.85))
        .padding(.horizontal, 5)
        .frame(height: 7)
        .background(.white.opacity(0.16))
    }

    private func dock(_ size: CGSize) -> some View {
        HStack(spacing: 2) {
            ForEach(0 ..< 7, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1.2, style: .continuous)
                    .fill(Self.dockColors[index % Self.dockColors.count])
                    .frame(width: 5, height: 5)
            }
        }
        .padding(2)
        .background(.white.opacity(0.22), in: RoundedRectangle(cornerRadius: 3, style: .continuous))
        .offset(y: size.height - 12)
    }

    private static let dockColors: [Color] = [
        .blue, .green, .orange, .pink, .teal, .indigo, .gray
    ]

}

/// The indicator in miniature — icon tile beside the glass band with
/// a sliver of waveform, drawn at thumbnail scale.
struct MiniPill: View {

    var body: some View {
        HStack(spacing: 1.5) {
            RoundedRectangle(cornerRadius: 1.8, style: .continuous)
                .fill(.white.opacity(0.9))
                .frame(width: 6.5, height: 6.5)
            Capsule()
                .fill(.black.opacity(0.42))
                .overlay { Capsule().strokeBorder(.white.opacity(0.28), lineWidth: 0.5) }
                .overlay {
                    HStack(spacing: 1) {
                        ForEach([0.3, 0.6, 0.9, 0.5, 0.8, 0.4, 0.7], id: \.self) { level in
                            Capsule().fill(.white.opacity(0.85)).frame(width: 0.8, height: 1 + 3.5 * level)
                        }
                        Circle().fill(Color(red: 0.78, green: 0.78, blue: 1)).frame(width: 2.2)
                    }
                }
                .frame(width: 40, height: 7.5)
        }
    }

}

/// The soft blue-violet desktop the thumbnails share — the same palette
/// the Style loops were recorded on.
struct Wallpaper: View {

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.10, green: 0.20, blue: 0.48),
                    Color(red: 0.30, green: 0.22, blue: 0.62),
                    Color(red: 0.62, green: 0.32, blue: 0.58)
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [Color(red: 1, green: 0.72, blue: 0.55).opacity(0.35), .clear],
                center: UnitPoint(x: 0.78, y: 1), startRadius: 0, endRadius: 120
            )
        }
    }

}

/// A Style card: the real pill, recorded from the app, looping
/// (`scripts/capture-ui.sh`). Reduce Motion — or a disabled row —
/// shows the still poster instead.
struct StyleThumbnail: View {

    let style: IndicatorStyle
    let playing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Wallpaper()
            if let poster = Self.posters[style] {
                Image(nsImage: poster).resizable().scaledToFill()
            }
            if playing, reduceMotion == false, let movie = Self.movie(style) {
                LoopingVideo(url: movie)
            }
        }
        .accessibilityHidden(true)
    }

    /// Still frames, read from the bundle once — the poster under the
    /// loop and the whole card under Reduce Motion.
    private static let posters: [IndicatorStyle: NSImage] = Dictionary(
        uniqueKeysWithValues: IndicatorStyle.allCases.compactMap { style in
            resource(style, suffix: "-poster", ext: "png")
                .flatMap(NSImage.init(contentsOf:))
                .map { (style, $0) }
        }
    )

    /// The recorded loop for `style`.
    static func movie(_ style: IndicatorStyle) -> URL? {
        resource(style, suffix: "", ext: "mp4")
    }

    /// `style-<case>[suffix].<ext>` from the app bundle.
    static func resource(_ style: IndicatorStyle, suffix: String, ext: String) -> URL? {
        Bundle.main.url(forResource: "style-\(style.rawValue)\(suffix)", withExtension: ext)
    }

}

/// A muted, endlessly looping movie — `AVPlayerLooper` over an
/// `AVPlayerLayer`; plays only while its window is visible.
struct LoopingVideo: NSViewRepresentable {

    let url: URL

    func makeNSView(context _: Context) -> LoopingVideoView {
        LoopingVideoView(url: url)
    }

    func updateNSView(_: LoopingVideoView, context _: Context) {}

    static func dismantleNSView(_ view: LoopingVideoView, coordinator _: ()) {
        view.stop()
    }

}

/// The layer-backed host behind `LoopingVideo`.
final class LoopingVideoView: NSView {

    private let url: URL
    private let playerLayer = AVPlayerLayer()
    /// Exists only while the window is visible — dropping it frees the
    /// decoded frames; the poster underneath covers the gap.
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    /// The window-visibility subscription — replaced on every move.
    private var occlusionObserver: (any NSObjectProtocol)?

    init(url: URL) {
        self.url = url
        super.init(frame: .zero)
        wantsLayer = true
        playerLayer.videoGravity = .resizeAspectFill
        layer = playerLayer
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    /// Plays while in a visible window — minimized, hidden, covered, or
    /// detached releases the player (`NSWindow.occlusionState`).
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let occlusionObserver {
            NotificationCenter.default.removeObserver(occlusionObserver)
        }
        occlusionObserver = window.map { window in
            NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeOcclusionStateNotification,
                object: window, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.occlusionChanged() }
            }
        }
        occlusionChanged()
    }

    /// Releases the player for good and drops the visibility
    /// subscription — the SwiftUI wrapper is going away.
    func stop() {
        release()
        if let occlusionObserver {
            NotificationCenter.default.removeObserver(occlusionObserver)
        }
        occlusionObserver = nil
    }

    private func occlusionChanged() {
        if window?.occlusionState.contains(.visible) == true {
            play()
        } else {
            release()
        }
    }

    private func play() {
        guard player == nil else { return }
        let player = AVQueuePlayer()
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        playerLayer.player = player
        self.player = player
        player.play()
    }

    private func release() {
        player?.pause()
        looper?.disableLooping()
        looper = nil
        player?.removeAllItems()
        playerLayer.player = nil
        player = nil
    }

}
