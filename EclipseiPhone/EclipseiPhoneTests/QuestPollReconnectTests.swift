//
//  QuestPollReconnectTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Testing
@testable import EclipseiPhone

@MainActor
struct QuestPollReconnectTests {

    @Test func refreshWaitsLongerWhileQuesoIsUnreachable() {
        #expect(QuestPollStatusPoll.delay(afterFailures: 0) == 2)
        #expect(QuestPollStatusPoll.delay(afterFailures: 1) == 2)
        #expect(QuestPollStatusPoll.delay(afterFailures: 2) == 4)
        #expect(QuestPollStatusPoll.delay(afterFailures: 3) == 8)
        #expect(QuestPollStatusPoll.delay(afterFailures: 9) == 10)
    }

    @Test func aSingleMissIsNotWorthANotice() {
        #expect(!QuestPollStatusPoll.showsReconnecting(failures: 1))
        #expect(QuestPollStatusPoll.showsReconnecting(failures: 2))
    }

    @Test func aPausedClockSaysPaused() {
        #expect(QuestPollHostViewController.pausedText(12_000) == "Paused 0:12")
        #expect(QuestPollHostViewController.pausedText(nil) == "Paused")
    }
}
