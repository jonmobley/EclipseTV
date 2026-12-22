//
//  WelcomeRuleTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Testing
import UIKit
@testable import EclipseiPhone

/// The welcome greets a new person once and never gets in anyone else's way.
@MainActor
struct WelcomeRuleTests {

    @Test func aNewPersonIsGreeted() {
        #expect(WelcomeRule.shouldShowAtLaunch(hasSeen: false, hasShows: false, isRunningTests: false))
    }

    @Test func itIsShownOnlyOnce() {
        #expect(!WelcomeRule.shouldShowAtLaunch(hasSeen: true, hasShows: false, isRunningTests: false))
    }

    @Test func someoneWhoAlreadyHasShowsIsNotGreeted() {
        #expect(!WelcomeRule.shouldShowAtLaunch(hasSeen: false, hasShows: true, isRunningTests: false))
    }

    @Test func testRunsAreNeverCovered() {
        #expect(!WelcomeRule.shouldShowAtLaunch(hasSeen: false, hasShows: false, isRunningTests: true))
    }

    @Test func thereAreThreeScreensEachWithWords() {
        #expect(WelcomePage.all.count == 3)
        for page in WelcomePage.all {
            #expect(!page.title.isEmpty)
            #expect(!page.body.isEmpty)
            #expect(!page.kicker.isEmpty)
        }
    }

    @Test func theWordsNameThisDeviceAndSayScreenNotTV() {
        let iPad = WelcomePage.all(deviceName: "iPad")
        let words = iPad.map { "\($0.title) \($0.body)" }.joined(separator: " ")
        #expect(words.contains("iPad"))
        #expect(!words.contains("iPhone"))
        #expect(!words.contains("TV"))
        #expect(words.contains("screen"))
        let iPhone = WelcomePage.all(deviceName: "iPhone").map(\.body).joined(separator: " ")
        #expect(iPhone.contains("iPhone") && !iPhone.contains("iPad"))
    }

    @Test func eachScreenHasItsOwnPictureAndColour() {
        let pages = WelcomePage.all
        #expect(Set(pages.map { "\($0.art)" }).count == pages.count)
        #expect(Set(pages.map(\.tint)).count == pages.count)
    }

    @Test func theButtonSaysNextUntilTheLastScreen() {
        #expect(WelcomeRule.primaryTitle(pageIndex: 0, pageCount: 3, offersFirstShow: true) == "Next")
        #expect(WelcomeRule.primaryTitle(pageIndex: 1, pageCount: 3, offersFirstShow: true) == "Next")
        #expect(WelcomeRule.primaryTitle(pageIndex: 2, pageCount: 3, offersFirstShow: true)
            == "Create Your First Show")
    }

    @Test func openedAgainFromSettingsItJustCloses() {
        #expect(!WelcomeRule.offersFirstShow(isReplay: true, hasShows: false))
        #expect(!WelcomeRule.offersFirstShow(isReplay: false, hasShows: true))
        #expect(WelcomeRule.offersFirstShow(isReplay: false, hasShows: false))
        #expect(WelcomeRule.primaryTitle(pageIndex: 2, pageCount: 3, offersFirstShow: false) == "Done")
    }

    @Test func theScreenLoadsOnItsFirstPage() {
        let welcome = WelcomeViewController(offersFirstShow: true)
        welcome.loadViewIfNeeded()
        #expect(welcome.pageIndex == 0)
        #expect(welcome.modalPresentationStyle == .formSheet)
    }
}
