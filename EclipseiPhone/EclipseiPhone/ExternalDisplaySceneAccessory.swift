//
//  ExternalDisplaySceneAccessory.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// Registers noninteractive external-display content for iOS 27+.
///
/// Beginning in iOS 27 the system no longer auto-connects
/// `windowExternalDisplayNonInteractive` scenes: without a registered scene
/// accessory, AirPlay / HDMI just mirrors the phone. The registration only
/// counts while the view controller holding it is on screen.
///
/// There is exactly one, held by an empty window behind the app's own, and it
/// never moves. Do not register on pages that get presented: each change of
/// registration makes iOS drop the external scene and build a new one, which
/// showed on the TV as a black flash on every menu, sheet and full-screen page
/// (2026-12-23). Because this window is never covered, no page needs one.
///
/// Until 2026-12-20 this went through the Objective-C runtime with selector
/// names guessed before the iOS 27 SDK shipped; the guesses were wrong, so on
/// iOS 27 nothing was registered and the TV showed a mirror of the phone.
@MainActor
enum ExternalDisplaySceneAccessory {

    /// The `UISceneAccessoryRegistration` on iOS 27+; the one `isDisplayAvailable` reads.
    private(set) static var registration: AnyObject?

    /// Holds the registration: behind the main window, never touched, never covered.
    private(set) static var holderWindow: UIWindow?

    /// Whether the system can currently present the registered accessory.
    ///
    /// True only after an iOS 27+ registration and while a display is
    /// available. On iOS 18–26 this stays false; connection still flows through
    /// the scene roles declared in Info.plist.
    static var isDisplayAvailable: Bool {
        guard #available(iOS 27.0, *),
              let registration = registration as? UISceneAccessoryRegistration
        else { return false }
        return registration.isAvailable
    }

    /// Registers the external-display accessory for the main window scene.
    ///
    /// Safe to call repeatedly: it only registers again once the scene holding
    /// the earlier registration is gone (iPad closing and reopening the window).
    static func register(in windowScene: UIWindowScene) {
        guard #available(iOS 27.0, *) else { return }
        if let scene = holderWindow?.windowScene, scene !== windowScene,
           UIApplication.shared.connectedScenes.contains(scene) {
            return
        }
        guard holderWindow?.windowScene !== windowScene else { return }

        let holder = UIViewController()
        let window = UIWindow(windowScene: windowScene)
        window.windowLevel = UIWindow.Level(UIWindow.Level.normal.rawValue - 1)
        window.isUserInteractionEnabled = false
        window.accessibilityElementsHidden = true
        window.rootViewController = holder
        window.isHidden = false
        holderWindow = window

        let configuration = UISceneConfiguration(
            name: "External Display",
            sessionRole: .windowExternalDisplayNonInteractive
        )
        configuration.delegateClass = ExternalSceneDelegate.self
        let made = holder.registerSceneAccessory(
            .externalNonInteractive(sceneConfiguration: configuration)
        )
        made.isEnabled = true
        registration = made
    }
}
