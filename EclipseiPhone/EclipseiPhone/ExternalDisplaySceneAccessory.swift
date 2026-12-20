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
/// accessory, AirPlay / HDMI just mirrors the phone. Apps must register a
/// `UISceneAccessory` on a presented main-interface view controller.
///
/// Until 2026-12-20 this went through the Objective-C runtime with selector
/// names guessed before the iOS 27 SDK shipped; the guesses were wrong, so on
/// iOS 27 nothing was registered and the TV showed a mirror of the phone.
@MainActor
enum ExternalDisplaySceneAccessory {

    /// Handle returned by `registerSceneAccessory(_:)` (a
    /// `UISceneAccessoryRegistration` on iOS 27+).
    private(set) static var registration: AnyObject?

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

    /// Registers the external-display accessory on `viewController` when supported.
    ///
    /// Safe to call repeatedly; only the first registration is kept.
    /// - Parameter viewController: A VC that stays presented in the main interface
    ///   (typically `iPhoneMainViewController`).
    static func register(on viewController: UIViewController) {
        guard registration == nil else { return }
        guard #available(iOS 27.0, *) else { return }

        let configuration = UISceneConfiguration(
            name: "External Display",
            sessionRole: .windowExternalDisplayNonInteractive
        )
        configuration.delegateClass = ExternalSceneDelegate.self

        let accessory = UISceneAccessory.externalNonInteractive(
            sceneConfiguration: configuration
        )
        let registration = viewController.registerSceneAccessory(accessory)
        registration.isEnabled = true
        Self.registration = registration
    }
}
