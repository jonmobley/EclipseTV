//
//  SingleMainWindow.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// Eclipse runs in one main window (iPad audit 2026-11-19).
///
/// The app owns one TV output, one camera, one Prompter and one music player, and each
/// main window would build its own main screen on top of them, restart the external
/// display manager and could snap Display Mode back to Landscape. Multiple scenes stay
/// on in Info.plist because the TV picture is a scene of its own
/// (`UIWindowSceneSessionRoleExternalDisplayNonInteractive`); with the key off UIKit
/// never makes a second scene at all. So a second *main* window is turned away here:
/// it is closed at once and the existing window is brought forward instead.
///
/// The window is also kept from shrinking below a phone-sized minimum, so an iPad window
/// can never be dragged into a shape no layout was designed for.
enum SingleMainWindow {

    /// Smallest main window on iPad (windowed apps / Stage Manager). About an upright
    /// iPhone's width, and tall enough for the header, hero and one row of cards.
    /// Short, wide windows are fine: they look like a phone on its side.
    static let minimumSize = CGSize(width: 375, height: 500)

    /// The pure rule: a new main window must give way when another is already up.
    static func shouldRefuse(newRole: UISceneSession.Role, otherMainWindowCount: Int) -> Bool {
        newRole == .windowApplication && otherMainWindowCount > 0
    }

    /// Main windows other than `scene` that already show Eclipse.
    static func otherMainScenes(than scene: UIScene) -> [UIWindowScene] {
        UIApplication.shared.connectedScenes.compactMap { other in
            guard other !== scene,
                  other.session.role == .windowApplication,
                  let windowScene = other as? UIWindowScene,
                  (windowScene.delegate as? SceneDelegate)?.window != nil
            else { return nil }
            return windowScene
        }
    }

    /// Applies the minimum window size. iPhone ignores it.
    static func applySizeRestrictions(to scene: UIWindowScene) {
        scene.sizeRestrictions?.minimumSize = minimumSize
    }

    /// Closes `session` (a second main window) and brings `existing` forward.
    static func refuse(_ session: UISceneSession, bringingForward existing: UIWindowScene) {
        // A turn later: destroying a session from inside its own willConnect is not reliable.
        DispatchQueue.main.async {
            UIApplication.shared.requestSceneSessionActivation(
                existing.session, userActivity: nil, options: nil, errorHandler: nil
            )
            UIApplication.shared.requestSceneSessionDestruction(session, options: nil, errorHandler: nil)
        }
    }
}
