//
//  OverviewNoticesView.swift
//  Main window module: Shows bundled open-source notices.
//

import SwiftUI

/// The bundled open-source notices — the text is read from
/// `NOTICE.txt` only when the sheet opens, and the release build
/// verifies the resource is packaged (`docs/legal.md`).
struct NoticesSheet: View {

    /// The notices body — bundled text in the app, injected in tests.
    let noticeText: String

    /// Sheet dismissal.
    @Environment(\.dismiss) private var dismiss

    /// Loads the notices from the bundle when the sheet is presented.
    init() {
        noticeText = Self.loadNotices()
    }

    /// Shows `noticeText` — the test seam.
    init(noticeText: String) {
        self.noticeText = noticeText
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Open-source notices")
                .font(.headline)
            ScrollView {
                Text(verbatim: noticeText)
                    .font(.caption)
                    .fontDesign(.monospaced)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minWidth: 460, minHeight: 320)
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
    }

    /// The bundled `NOTICE.txt`, or a localized fallback when the
    /// resource did not ship in this build.
    private static func loadNotices() -> String {
        guard
            let url = Bundle.main.url(forResource: "NOTICE", withExtension: "txt"),
            let text = try? String(contentsOf: url, encoding: .utf8)
        else {
            return String(localized: "Notices are unavailable.")
        }
        return text
    }

}
