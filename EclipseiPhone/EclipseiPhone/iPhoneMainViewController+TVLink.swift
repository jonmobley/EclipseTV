//
//  iPhoneMainViewController+TVLink.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit
import MultipeerConnectivity

/// The Apple TV a scanned QR code named, while the phone looks for it. Auto-connect invites
/// only that TV until it connects, so a paired TV nearby (or a different new one) can't take
/// the scanned code. Nil when no scan is waiting.
@MainActor
enum TVLinkTarget {
    static var name: String?

    /// Whether auto-connect may invite `peer` while a scan is waiting.
    static func allows(_ peer: MCPeerID) -> Bool {
        guard let name else { return true }
        return peer.displayName == name
    }
}

// MARK: - Connect from a scanned Apple TV QR code

extension iPhoneMainViewController {

    /// Connects to the Apple TV whose QR code was scanned: the same as typing its code in
    /// Connect EclipseTV, without the typing. A code the TV no longer shows (it changes after
    /// each new phone) is refused by the TV like a mistyped one.
    func connect(using link: TVConnectLink) {
        if isConnected(), let peer = selectedPeer, link.tvName == nil || peer.displayName == link.tvName {
            showPresentationToast("Connected to \(peer.displayName)")
            return
        }
        if isConnected() {
            // Scanned a different TV: leave this one first.
            connectionManager.disconnect()
            updateConnectedState(false, peer: nil)
        }
        TVLinkTarget.name = link.tvName
        if let name = link.tvName { preferredTVName = name }
        isConnectionPaused = false
        connectionManager.autoConnectEnabled = true
        selectedPeer = nil
        connectionManager.setPendingPairingPIN(link.code)
        startSearching()
        let peers = connectionManager.discoveredPeers
        let target = link.tvName.map { name in peers.first(where: { $0.displayName == name }) } ?? peers.first
        if let target {
            selectedPeer = target
            connectionManager.invitePeer(target)
        }
        showPresentationToast("Connecting to \(link.tvName ?? "Apple TV")…")
    }
}
