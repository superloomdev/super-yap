//
//  PrimaryAction.swift
//  Main window module: purpose.
//

import SwiftUI

public extension View {

    /// The one prominent-button treatment (`docs/ui.md` "Shared
    /// components"): `.borderedProminent` — the SDK's own filled
    /// accent button, which draws reliably everywhere.
    func primaryAction() -> some View {
        buttonStyle(.borderedProminent)
    }

}
