//
//  HomePagerSwipeRuleTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Testing
import UIKit
@testable import EclipseiPhone

/// A swipe on a strip that scrolls sideways must never turn the home pager:
/// reaching the end of a Show's ribbon used to nudge the whole page.
@MainActor
struct HomePagerSwipeRuleTests {

    @Test func aStripWithMoreCardsThanFitOwnsItsSwipes() {
        #expect(HomePagerSwipeRule.ownsSidewaysSwipes(
            isScrollEnabled: true, contentWidth: 900, visibleWidth: 390,
            alwaysBouncesSideways: false
        ))
    }

    @Test func aShortRibbonThatBouncesOwnsItsSwipes() {
        #expect(HomePagerSwipeRule.ownsSidewaysSwipes(
            isScrollEnabled: true, contentWidth: 200, visibleWidth: 390,
            alwaysBouncesSideways: true
        ))
    }

    @Test func anUpAndDownListLeavesSwipesToThePager() {
        #expect(!HomePagerSwipeRule.ownsSidewaysSwipes(
            isScrollEnabled: true, contentWidth: 390, visibleWidth: 390,
            alwaysBouncesSideways: false
        ))
        // Rounding in a layout pass is not "more content than fits".
        #expect(!HomePagerSwipeRule.ownsSidewaysSwipes(
            isScrollEnabled: true, contentWidth: 390.5, visibleWidth: 390,
            alwaysBouncesSideways: false
        ))
    }

    @Test func aStripThatCannotScrollLeavesSwipesToThePager() {
        #expect(!HomePagerSwipeRule.ownsSidewaysSwipes(
            isScrollEnabled: false, contentWidth: 900, visibleWidth: 390,
            alwaysBouncesSideways: true
        ))
        #expect(!HomePagerSwipeRule.ownsSidewaysSwipes(
            isScrollEnabled: true, contentWidth: 900, visibleWidth: 0,
            alwaysBouncesSideways: true
        ))
    }

    @Test func thePagerFindsARibbonUnderTheFingerButNotAGrid() {
        let pager = HomePagerScrollView(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        pager.contentSize = CGSize(width: 390 * 4, height: 800)

        // An up-and-down grid filling the page, with a ribbon across its top.
        let grid = UIScrollView(frame: pager.bounds)
        grid.contentSize = CGSize(width: 390, height: 3000)
        pager.addSubview(grid)

        let ribbon = UIScrollView(frame: CGRect(x: 0, y: 100, width: 390, height: 90))
        ribbon.contentSize = CGSize(width: 1200, height: 90)
        let card = UIView(frame: CGRect(x: 10, y: 5, width: 140, height: 80))
        ribbon.addSubview(card)
        pager.addSubview(ribbon)

        #expect(pager.isOnSidewaysScroller(CGPoint(x: 60, y: 140)))   // on a card
        #expect(pager.isOnSidewaysScroller(CGPoint(x: 300, y: 140)))  // between cards
        #expect(!pager.isOnSidewaysScroller(CGPoint(x: 200, y: 500))) // on the grid
    }
}
