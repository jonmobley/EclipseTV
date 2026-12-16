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

    /// A link from outside the app (a scanned QR code, or a link on a page or in a message)
    /// asks first, like the Camera Mode link: it must never switch the phone to another TV
    /// mid-show by itself. Already on that TV: just say so.
    func confirmTVLink(_ link: TVConnectLink) {
        let name = link.tvName ?? "this Apple TV"
        if isConnected(), let peer = selectedPeer, link.tvName == nil || peer.displayName == link.tvName {
            showPresentationToast("Connected to \(peer.displayName)")
            return
        }
        let message = isConnected()
            ? "This phone will leave \(selectedPeer?.displayName ?? "the Apple TV it is on") and connect to \(name)."
            : "Connect this phone to \(name) with the code from its screen."
        let alert = UIAlertController(title: "Connect to \(name)?", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Connect", style: .default) { [weak self] _ in
            self?.connect(using: link)
        })
        alert.preferConfirmAction()
        var top: UIViewController = self
        while let presented = top.presentedViewController { top = presented }
        top.present(alert, animated: true)
    }

    /// Connects to the Apple TV whose QR code was scanned (after `confirmTVLink`): the same as typing its code in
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
