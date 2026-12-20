//
//  ExternalDisplaySceneAccessory.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import ObjectiveC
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

    /// Registration on the main interface (a `UISceneAccessoryRegistration` on
    /// iOS 27+); the one `isDisplayAvailable` reads.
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
    /// - Parameter viewController: The main interface (`iPhoneMainViewController`);
    ///   the registration goes on its navigation controller when it has one.
    static func register(on viewController: UIViewController) {
        guard registration == nil else { return }
        guard #available(iOS 27.0, *) else { return }
        // The navigation controller, not the page inside it: a pushed page
        // (Library, a playlist) takes `viewController` off screen just as a
        // full-screen page does, and the TV went back to mirroring.
        registration = makeRegistration(
            on: viewController.navigationController ?? viewController
        )
        followPresentations()
    }

    // MARK: - Pages that cover the main interface

    /// iOS 27 shows the external scene only while the view controller that
    /// registered it is on screen. A `.fullScreen` page (Camera, the browser,
    /// the PDF reader, a system picker…) takes the main interface off screen,
    /// and the TV fell back to mirroring until the page closed. The system
    /// uses the registration of the topmost presented view controller, so every
    /// presented view controller gets one too, for as long as it lives.
    private static var registrationKey: UInt8 = 0
    private static var followsPresentations = false

    /// Gives `presented` its own registration (kept with the view controller).
    fileprivate static func cover(_ presented: UIViewController) {
        guard #available(iOS 27.0, *), registration != nil else { return }
        guard objc_getAssociatedObject(presented, &registrationKey) == nil else { return }
        objc_setAssociatedObject(
            presented,
            &registrationKey,
            makeRegistration(on: presented),
            .OBJC_ASSOCIATION_RETAIN_NONATOMIC
        )
    }

    @available(iOS 27.0, *)
    private static func makeRegistration(
        on viewController: UIViewController
    ) -> UISceneAccessoryRegistration {
        let configuration = UISceneConfiguration(
            name: "External Display",
            sessionRole: .windowExternalDisplayNonInteractive
        )
        configuration.delegateClass = ExternalSceneDelegate.self
        let registration = viewController.registerSceneAccessory(
            .externalNonInteractive(sceneConfiguration: configuration)
        )
        registration.isEnabled = true
        return registration
    }

    /// Hooks `present(_:animated:completion:)` once, so pages added later (and
    /// system pickers) are covered without each call site remembering to.
    private static func followPresentations() {
        guard !followsPresentations else { return }
        followsPresentations = true
        let original = #selector(UIViewController.present(_:animated:completion:))
        let replacement = #selector(UIViewController.eclipse_present(_:animated:completion:))
        guard let originalMethod = class_getInstanceMethod(UIViewController.self, original),
              let replacementMethod = class_getInstanceMethod(UIViewController.self, replacement)
        else { return }
        method_exchangeImplementations(originalMethod, replacementMethod)
    }
}

extension UIViewController {
    /// Stands in for `present(_:animated:completion:)` after
    /// `ExternalDisplaySceneAccessory.followPresentations()`; the call inside
    /// reaches UIKit's own implementation (the two are exchanged).
    @objc fileprivate func eclipse_present(
        _ viewControllerToPresent: UIViewController,
        animated flag: Bool,
        completion: (() -> Void)?
    ) {
        ExternalDisplaySceneAccessory.cover(viewControllerToPresent)
        eclipse_present(viewControllerToPresent, animated: flag, completion: completion)
    }
}
