//
//  ImageViewController+IdlePark.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - AirPlay Overlay Park

extension ImageViewController {

    /// Opaque fullscreen cover while the companion parks EclipseTV for an AirPlay overlay.
    private static var parkCoverTag: Int { 2_401 }

    /// Whether the companion has parked this TV (black cover on top of library).
    var isIdleParked: Bool {
        view.viewWithTag(Self.parkCoverTag) != nil
    }

    /// Parks on a solid stage (`true`) or clears park (`false`). `isWhite`
    /// makes the stage white (Blackout's White on the phone).
    func connectionManager(
        _ manager: ConnectionManager,
        didReceiveIdleModeBlack isBlack: Bool,
        isWhite: Bool
    ) {
        if isBlack {
            hideIdleScreen()
            applyIdleParkBlack(isWhite: isWhite)
        } else {
            clearIdlePark(restoreDisplay: true)
            showIdleScreenIfReady()
        }
    }

    /// Shows a solid cover and stops any playing video under it.
    /// - Parameter isWhite: White cover instead of black. An already parked
    ///   stage just changes colour.
    /// A phone's Blackout (black or white cover) stays up when that phone goes away,
    /// so a Wi-Fi blip mid-show never flashes content. But only a phone can lift it,
    /// so with no phone connected the remote's Menu button lifts it instead of
    /// leaving the TV stuck on a blank screen.
    var liftsOrphanedBlackoutOnMenu: Bool {
        isIdleParked && (connectionManager?.connectedPeerCount ?? 0) == 0
    }

    func applyIdleParkBlack(isWhite: Bool = false) {
        let fill: UIColor = isWhite ? .white : .black
        if let cover = view.viewWithTag(Self.parkCoverTag) {
            cover.backgroundColor = fill
            return
        }
        retireCurrentPlayer(stopBroadcasting: true)
        imageView.isHidden = true
        playerView.view.isHidden = true

        let cover = UIView()
        cover.backgroundColor = fill
        cover.tag = Self.parkCoverTag
        cover.isUserInteractionEnabled = false
        cover.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(cover)
        NSLayoutConstraint.activate([
            cover.topAnchor.constraint(equalTo: view.topAnchor),
            cover.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            cover.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            cover.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        view.bringSubviewToFront(cover)
        // Keep toast above park so reconnect / status can still be seen.
        view.bringSubviewToFront(toastView)
    }

    /// Removes the park cover. When `restoreDisplay` is true and we are still in
    /// fullscreen with a current item, re-shows that item; otherwise leaves grid alone.
    func clearIdlePark(restoreDisplay: Bool) {
        guard let cover = view.viewWithTag(Self.parkCoverTag) else { return }
        cover.removeFromSuperview()
        guard restoreDisplay, !isInGridMode, dataSource.getCurrentPath() != nil else { return }
        displayCurrentWithPreferredTransition()
    }

    /// Clears park before a companion play request so the chosen item is visible.
    func clearIdleParkForPlayRequest() {
        clearIdlePark(restoreDisplay: false)
    }
}
