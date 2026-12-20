//
//  PairingCopy.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation

/// Words and rules for linking an iPhone, shared by the pairing screen, the
/// first-time empty screen and the hint under the grid.
///
/// The steps name the iPhone's real path (Settings → EclipseTV → Connect /
/// Enter Pairing Code…). The TV used to say "choose Connect", a button the
/// iPhone does not have.
///
/// Thread Safety: Pure; safe from any thread.
enum PairingCopy {

    /// Heading on the pairing screen.
    static let title = "Link your iPhone"

    /// Steps above the code on the pairing screen.
    static let steps = "On your iPhone, open Eclipse and go to Settings → EclipseTV → Connect. Enter this code:"

    /// Body on the first-time empty screen, above its own code.
    static let emptyStateBody = "On your iPhone, open Eclipse and go to Settings → EclipseTV → Connect, then enter the code below."

    /// Words before the code in the hint under the grid.
    static let gridHintLead = "Link your iPhone: in Eclipse, open Settings → EclipseTV and enter"

    /// Whether the grid shows the "Link your iPhone" hint.
    /// - Parameter hasPairedPhone: At least one iPhone has paired with this TV.
    /// - Returns: `true` until the first iPhone pairs (and again after Forget).
    static func showsGridHint(hasPairedPhone: Bool) -> Bool {
        !hasPairedPhone
    }

    /// The code as people read it aloud: "289 975".
    /// - Parameter pin: The six-digit pairing code.
    /// - Returns: The code split in two, or `pin` unchanged if it is not a valid code.
    static func formatted(_ pin: String) -> String {
        let normalized = PeerPairing.normalizePIN(pin)
        guard PeerPairing.isValidPIN(normalized) else { return pin }
        let mid = normalized.index(normalized.startIndex, offsetBy: 3)
        return "\(normalized[..<mid]) \(normalized[mid...])"
    }
}
