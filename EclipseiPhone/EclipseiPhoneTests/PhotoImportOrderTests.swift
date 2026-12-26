//
//  PhotoImportOrderTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import XCTest
@testable import EclipseiPhone

final class PhotoImportOrderTests: XCTestCase {

    func testReleasesInPickOrderAsEarlierPicksFinish() {
        var order = PhotoImportOrder<String>(indexes: [0, 2, 3])
        XCTAssertEqual(order.finish(2, with: "b"), [])
        XCTAssertEqual(order.finish(0, with: "a"), ["a", "b"])
        XCTAssertEqual(order.finish(3, with: "c"), ["c"])
    }

    func testAFailedPickDoesNotHoldBackLaterOnes() {
        var order = PhotoImportOrder<String>(indexes: [0, 1])
        XCTAssertEqual(order.finish(1, with: "b"), [])
        XCTAssertEqual(order.finish(0, with: nil), ["b"])
    }

    func testDrainReturnsWhatACancelledPickWasHolding() {
        var order = PhotoImportOrder<String>(indexes: [0, 1, 2])
        _ = order.finish(2, with: "c")
        XCTAssertEqual(order.drain(), ["c"])
        XCTAssertEqual(order.drain(), [])
    }
}
