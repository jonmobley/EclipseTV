//
//  EclipseWebScrollSyncTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Testing
@testable import EclipseiPhone

struct EclipseWebScrollSyncTests {

    @Test func readsAPanelScroll() {
        let event = EclipseWebScrollSync.Event(
            messageBody: ["path": "#main > div:nth-of-type(2)", "x": 0.25, "y": 0.5]
        )
        #expect(event?.path == "#main > div:nth-of-type(2)")
        #expect(event?.x == 0.25)
        #expect(event?.y == 0.5)
    }

    @Test func keepsFractionsInRange() {
        let event = EclipseWebScrollSync.Event(messageBody: ["path": "#main", "x": -1.0, "y": 7.0])
        #expect(event?.x == 0)
        #expect(event?.y == 1)
    }

    @Test func ignoresMessagesWithoutAPanel() {
        #expect(EclipseWebScrollSync.Event(messageBody: "scroll") == nil)
        #expect(EclipseWebScrollSync.Event(messageBody: ["x": 0.5, "y": 0.5]) == nil)
    }
}
