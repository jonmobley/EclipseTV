//
//  LiveHeaderView+DetachedTransport.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Transport Docked Under the Picture (phone-played video)

/// When the hero plays the video itself (nothing connected, or a phone Preview)
/// the hero *is* the picture, so the transport moves to a one-row bar the host
/// docks under it and nothing covers the video, playing or paused.
///
/// A TV-driven hero (AirPlay / Eclipse TV) is a remote for a picture that is
/// somewhere else, and keeps its transport on the hero.
extension LiveHeaderView {

    /// The hero's content calls for the docked row, wherever it ends up fitting.
    var wantsDetachedTransport: Bool {
        detachedTransport != nil && isLibraryVideoPreviewActive && wantsPlaybackControls
    }

    /// The docked row is in use, so `controls` stay off the picture.
    var usesDetachedTransport: Bool {
        wantsDetachedTransport && detachedTransportHasRoom
    }

    /// The docked row sends the same commands as the on-picture transport.
    func wireDetachedTransport() {
        guard let bar = detachedTransport else { return }
        bar.onTogglePlayPause = { [weak self] in self?.onTogglePlayPause?() }
        bar.onSkip = { [weak self] delta in self?.onSkip?(delta) }
        bar.onSeek = { [weak self] position in self?.onSeek?(position) }
    }

    /// Keeps tucked state and the host in step with the hero's content.
    /// Called from `applyCollapseChrome`, which runs after every content change.
    func syncDetachedTransport() {
        if usesDetachedTransport, isTransportChromeTucked {
            // Tucking belongs to the on-picture transport; a tucked flag left
            // behind would also hide the expand control.
            cancelTransportAutoHide()
            isTransportChromeTucked = false
            controls.accessibilityElementsHidden = false
        }
        let wants = wantsDetachedTransport
        guard wants != reportedDetachedTransportNeed else { return }
        reportedDetachedTransportNeed = wants
        onDetachedTransportNeedChange?()
    }
}
