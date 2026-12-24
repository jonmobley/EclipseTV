//
//  LiveCardFilterTests.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import XCTest
@testable import EclipseiPhone

final class LiveCardFilterTests: XCTestCase {

    func testButtonNeedsTwoLiveCardsOrOneOutOfSight() {
        XCTAssertFalse(LiveCardFilter.offersButton(liveCount: 0, loneLiveCardIsHidden: false))
        XCTAssertFalse(LiveCardFilter.offersButton(liveCount: 1, loneLiveCardIsHidden: false))
        XCTAssertTrue(LiveCardFilter.offersButton(liveCount: 1, loneLiveCardIsHidden: true))
        XCTAssertTrue(LiveCardFilter.offersButton(liveCount: 2, loneLiveCardIsHidden: false))
    }

    func testACardTurnedOffStaysUntilTheFilterEnds() {
        let filter = LiveCardFilter(liveIds: ["a", "b"], allIds: ["a", "b", "c"])
        let next = filter.updated(liveIds: ["b"], allIds: ["a", "b", "c"])
        XCTAssertEqual(next?.cardIds, ["a", "b"])
    }

    func testACardThatGoesLiveJoins() {
        let filter = LiveCardFilter(liveIds: ["a"], allIds: ["a", "b"])
        let next = filter.updated(liveIds: ["b"], allIds: ["a", "b"])
        XCTAssertEqual(next?.cardIds, ["a", "b"])
    }

    func testAddingACardEndsTheFilter() {
        let filter = LiveCardFilter(liveIds: ["a"], allIds: ["a"])
        XCTAssertNil(filter.updated(liveIds: ["a"], allIds: ["a", "new"]))
    }

    func testRemovingEveryFilteredCardEndsTheFilter() {
        let filter = LiveCardFilter(liveIds: ["a"], allIds: ["a", "b"])
        XCTAssertNil(filter.updated(liveIds: [], allIds: ["b"]))
    }
}
