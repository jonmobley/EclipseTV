//
//  LibraryGridViewController+HeroTransportBar.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Video Transport Under the Preview (phone-played video)

/// While the phone plays a video in the preview itself (nothing connected, or a
/// phone Preview), the transport is a one-row bar under the preview instead of
/// a panel on top of the picture. A TV-driven preview keeps the on-picture
/// transport: there the preview is a remote, and the real picture is on the TV.
///
/// The row needs `PlaybackControlsView.barMinimumWidth`; a narrower preview
/// (Vertical on a phone) keeps the on-picture transport.
extension LibraryGridViewController {

    /// Whether a preview this wide has room for the one-row transport.
    static func heroTransportBarFits(heroWidth: CGFloat) -> Bool {
        heroWidth >= PlaybackControlsView.barMinimumWidth
    }

    /// Height the row takes under the preview (0 when it is not showing).
    static func heroTransportBarHeight(
        showsLiveHero: Bool,
        wantsRow: Bool,
        fits: Bool
    ) -> CGFloat {
        showsLiveHero && wantsRow && fits ? PlaybackControlsView.barHeight : 0
    }

    /// Height the row takes right now. Derived from geometry, like the grid
    /// inset that includes it.
    var heroTransportBarHeight: CGFloat {
        Self.heroTransportBarHeight(
            showsLiveHero: showsLiveHero,
            wantsRow: liveHeader.wantsDetachedTransport,
            fits: isSideBySideChrome
                ? sideBySideTransportBarFits
                : Self.heroTransportBarFits(heroWidth: estimatedExpandedHeroWidth())
        )
    }

    /// Opens or parks the row. Runs in every chrome pass, after the hero is sized.
    func layoutHeroTransportBar() {
        let wants = liveHeader.wantsDetachedTransport
        let shows = heroTransportBarHeight > 0
        presentedHeroTransportNeed = wants
        // With no room the hero keeps its own transport on the picture.
        liveHeader.detachedTransportHasRoom = shows || !wants
        heroTransportBarHeightConstraint?.constant = shows
            ? PlaybackControlsView.barHeight
            : 0
        heroTransportBar.alpha = shows ? 1 : 0
        heroTransportBar.isUserInteractionEnabled = shows
        if shows {
            view.bringSubviewToFront(heroTransportBar)
        }
    }

    /// The hero started or stopped playing a video itself.
    ///
    /// Deferred a turn: the hero reports this from inside its own content
    /// refresh (and layout passes), and swapping one video for another reports
    /// off then on, which should cost no layout at all.
    func scheduleHeroTransportBarSync() {
        guard !isHeroTransportSyncScheduled else { return }
        isHeroTransportSyncScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isHeroTransportSyncScheduled = false
            self.syncHeroTransportBar()
        }
    }

    /// Eases the row, the grid inset and everything docked below to the new layout.
    private func syncHeroTransportBar() {
        guard isViewLoaded,
              liveHeader.wantsDetachedTransport != presentedHeroTransportNeed else { return }
        guard showsLiveHero, view.window != nil,
              !UIAccessibility.isReduceMotionEnabled else {
            applyHeroChrome()
            return
        }
        // Settle unrelated pending layout so only this change animates.
        view.layoutIfNeeded()
        UIView.animate(
            withDuration: 0.25,
            delay: 0,
            options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseInOut],
            animations: { [self] in
                applyHeroChrome()
                view.layoutIfNeeded()
            }
        )
    }
}
