//
//  WelcomeRule.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// One screen of the first-launch welcome.
struct WelcomePage: Equatable {
    /// Small coloured word above the title.
    let kicker: String
    let title: String
    let body: String
    let art: WelcomeArt
    let tint: UIColor

    /// The three screens, in order. Words are the owner's to change.
    static let all: [WelcomePage] = [
        WelcomePage(
            kicker: "BUILD",
            title: "Make a Show",
            body: "A Show is the set of photos, videos and websites you present together.",
            art: .show,
            tint: .systemIndigo
        ),
        WelcomePage(
            kicker: "PRESENT",
            title: "Put it on a TV",
            body: "Turn on AirPlay or plug in HDMI, then tap a card to show it.",
            art: .tv,
            tint: .systemTeal
        ),
        WelcomePage(
            kicker: "REHEARSE",
            title: "No TV yet? Practice",
            body: "Everything works on your iPhone first. Connect a TV when you are ready.",
            art: .practice,
            tint: .systemOrange
        )
    ]
}

/// When the welcome is shown, and what its last button says.
enum WelcomeRule {

    static let seenKey = "EclipseTV.welcome.seen"

    /// Shown once, to someone new. A person who already has Shows (an update
    /// from an earlier build, or Shows arriving from iCloud) is not new.
    static func shouldShowAtLaunch(hasSeen: Bool, hasShows: Bool, isRunningTests: Bool) -> Bool {
        !hasSeen && !hasShows && !isRunningTests
    }

    /// The last screen offers a first Show only at first launch with none yet;
    /// opened again from Settings it just closes.
    static func offersFirstShow(isReplay: Bool, hasShows: Bool) -> Bool {
        !isReplay && !hasShows
    }

    static func primaryTitle(pageIndex: Int, pageCount: Int, offersFirstShow: Bool) -> String {
        guard pageIndex >= pageCount - 1 else { return "Next" }
        return offersFirstShow ? "Create Your First Show" : "Done"
    }

    // MARK: - Stored

    static var hasSeen: Bool {
        get { UserDefaults.standard.bool(forKey: seenKey) }
        set { UserDefaults.standard.set(newValue, forKey: seenKey) }
    }

    static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }
}
