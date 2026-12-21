//
//  iPhoneMainViewController+Welcome.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

extension iPhoneMainViewController {

    /// Shows the welcome once, to someone with no Shows who has never seen it.
    /// Called when the main screen first appears.
    func presentWelcomeIfNeeded() {
        let hasShows = !LocalAlbumStore.shared.albums.isEmpty
        guard WelcomeRule.shouldShowAtLaunch(
            hasSeen: WelcomeRule.hasSeen,
            hasShows: hasShows,
            isRunningTests: WelcomeRule.isRunningTests
        ) else {
            // Someone who already has Shows is never greeted later (say, after
            // deleting them all).
            if hasShows { WelcomeRule.hasSeen = true }
            return
        }
        // Something else already took the screen (a link asking to connect a TV,
        // Camera Mode): leave it, and greet on the next launch instead.
        guard presentedViewController == nil, view.window != nil else { return }
        WelcomeRule.hasSeen = true
        let welcome = WelcomeViewController(offersFirstShow: true) { [weak self] in
            self?.promptNewAlbum()
        }
        present(welcome, animated: true)
    }
}
