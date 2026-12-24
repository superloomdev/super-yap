//
//  PointingHand.swift
//  Main window module: purpose.
//

import AppKit
import SwiftUI

public extension View {

    /// Pointing-hand cursor on hover — every clickable surface uses it
    /// (`docs/ui-motion.md` "every clickable shows the pointing-hand
    /// cursor"). SwiftUI views have no cursor support, so this pushes
    /// AppKit's `NSCursor` for the hover's duration.
    func pointingHand() -> some View {
        onHover { hovering in
            if hovering {
                NSCursor.pointingHand.push()
            } else {
                NSCursor.pop()
            }
        }
    }

}
