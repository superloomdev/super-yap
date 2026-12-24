//
//  StatusBarView.swift
//  Main window module: The 28 pt status strip pinned to the window bottom, shared by all tabs.
//

import SwiftUI

/// The 28 pt status strip pinned to the window bottom, shared by all tabs
/// (`docs/ui.md` "Status bar"). `.bar` material, thin top separator —
/// `MainWindowView` draws the `Divider` above it. Only amber (missing)
/// items are buttons; ready/busy items are display-only. A thin shell
/// over `StatusBarViewModel`.
public struct StatusBarView: View {

    private let viewModel: StatusBarViewModel
    /// The item under the cursor — drives the 0.12 s hover highlight.
    @State private var hovered: StatusItem.Kind?

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    /// Creates the strip.
    public init(viewModel: StatusBarViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            ForEach(viewModel.items) { item in
                if item.isClickable {
                    Button {
                        viewModel.open(item)
                    } label: {
                        StatusItemContent(item: item)
                            .padding(.horizontal, 12)
                            .frame(height: 30)
                            .modifier(
                                HoverHighlight(active: hovered == item.kind, reduceTransparency: reduceTransparency)
                            )
                    }
                    .buttonStyle(.plain)
                    .pointingHand()
                    .onHover { hovered = $0 ? item.kind : nil }
                } else {
                    StatusItemContent(item: item)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .accessibilityElement(children: .combine)
                }
            }
            Spacer(minLength: 0)
        }
        .animation(.easeOut(duration: 0.12), value: hovered)
        .frame(maxWidth: .infinity)
        .modifier(StripSurface(reduceTransparency: reduceTransparency))
    }

}

/// The item hover highlight — interactive glass on macOS 26+, the
/// drawn 8% fill below it (`docs/ui.md` "Status bar").
private struct HoverHighlight: ViewModifier {

    let active: Bool
    let reduceTransparency: Bool

    func body(content: Content) -> some View {
        let useGlass = GlassPolicy.resolve(
            isGlassAvailable: true,
            reduceTransparency: reduceTransparency, forceFallback: false
        ) == .glass
        if #available(macOS 26, *), useGlass {
            content.glassEffect(
                active ? .regular.interactive() : .clear,
                in: Capsule()
            )
        } else {
            content.background(
                active ? Color.primary.opacity(0.08) : Color.clear
            )
        }
    }

}

/// The floating bar's surface — capsule glass on macOS 26+, a material
/// capsule with separator stroke + drop shadow below (`docs/ui.md`
/// "Status bar").
private struct StripSurface: ViewModifier {

    let reduceTransparency: Bool

    func body(content: Content) -> some View {
        let useGlass = GlassPolicy.resolve(
            isGlassAvailable: true,
            reduceTransparency: reduceTransparency, forceFallback: false
        ) == .glass
        if #available(macOS 26, *), useGlass {
            content.glassEffect(.regular, in: Capsule())
        } else {
            content
                .background(.regularMaterial, in: Capsule())
                .overlay(
                    Capsule().stroke(
                        Color(nsColor: .separatorColor), lineWidth: 0.5
                    )
                )
                .shadow(
                    color: .black.opacity(0.12), radius: 6, y: 2
                )
        }
    }

}

/// One item's visual — keycaps for the hotkey, SF Symbol otherwise,
/// then the optional text (`docs/ui.md` "Status bar").
private struct StatusItemContent: View {

    let item: StatusItem

    var body: some View {
        HStack(spacing: 5) {
            if let keycaps = item.keycaps {
                KeyCapRow(caps: keycaps, size: 18, tint: Self.iconColor(item.tint))
            } else if let icon = item.icon {
                Image(systemName: icon)
                    .foregroundStyle(Self.iconColor(item.tint))
            }
            if let title = item.title {
                Text(title)
                    .foregroundStyle(Self.textColor(item.tint))
            }
        }
        .font(.caption)
    }

    /// The symbol/keycap tint per state.
    private static func iconColor(_ tint: StatusItem.Tint) -> Color {
        switch tint {
        case .green: .green
        case .amber: .orange
        case .secondary: .secondary
        }
    }

    /// Ready and in-flight text stays secondary. Missing access is amber.
    private static func textColor(_ tint: StatusItem.Tint) -> Color {
        tint == .amber ? .orange : .secondary
    }

}
