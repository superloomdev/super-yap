//
//  NoticeLayout.swift
//  Indicator module: Shared notice geometry — the rendered text picks the 34 or 60 pt band.
//

import AppKit

/// Notice-pill layout — the shared text and geometry for the amber
/// error notice, so a two-line message centers inside a 60 pt band
/// and the Dismiss glyph lives in the icon tile instead of the band
/// (`docs/ui.md` "State visuals").
@MainActor
enum NoticeLayout {

    /// The notice text face — the same size the other labels use.
    static let font = NSFont.systemFont(ofSize: 11.5)
    /// Left/right breathing room for text inside the band.
    static let horizontalInset: CGFloat = 12
    /// The tall band a wrapped notice occupies.
    static let tallHeight: CGFloat = 60

    /// The width a notice may wrap at inside `dockWidth`'s band.
    static func textWidth(dockWidth: CGFloat) -> CGFloat {
        DockLayout.bandRect(dockWidth: dockWidth, dockHeight: DockLayout.size.height).width - 2 * horizontalInset
    }

    /// 34 pt when the message fits one line at `dockWidth`, 60 pt when
    /// it must wrap — the same text the band renders decides.
    static func height(for text: String, dockWidth: CGFloat) -> CGFloat {
        let singleWidth = (text as NSString).size(withAttributes: [.font: font]).width
        return text.contains("\n") || ceil(singleWidth) > textWidth(dockWidth: dockWidth)
            ? tallHeight : DockLayout.size.height
    }

}
