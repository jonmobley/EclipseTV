//
//  QuestPollDeletedCardTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation
import LivePollKit
import Testing
@testable import EclipseiPhone

@MainActor
struct QuestPollDeletedCardTests {

    @Test func pollMissingFromTheAccountIsDeleted() {
        let decks = [LivePollDeckSummary(id: "kept", title: "Kept", questionCount: 2)]
        #expect(QuestPollDeletedCard.isDeleted(pollId: "gone", in: decks))
        #expect(!QuestPollDeletedCard.isDeleted(pollId: "kept", in: decks))
    }

    @Test func messageNamesThePollWhenItHasAName() {
        #expect(QuestPollDeletedCard.message(title: " Icebreaker ").hasPrefix("“Icebreaker” is no longer"))
        #expect(QuestPollDeletedCard.message(title: "  ").hasPrefix("This card's poll is no longer"))
    }

    @Test func deletingAShowRemovesOnlyItsPollCards() throws {
        let suite = "QuestPollDeletedCardTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = LivePollStore(defaults: defaults)
        let deletedShow = UUID()
        let keptShow = UUID()
        let first = ShowLivePoll(showId: deletedShow, pollId: "a", title: "A", questionCount: 1)
        let second = ShowLivePoll(showId: deletedShow, pollId: "b", title: "B", questionCount: 1)
        let kept = ShowLivePoll(showId: keptShow, pollId: "c", title: "C", questionCount: 1)
        [first, second, kept].forEach(store.applyRemote)

        store.deleteAll(forShowId: deletedShow)

        #expect(store.polls.map(\.id) == [kept.id])
        // The removed cards no longer count as uploaded, so nothing re-sends them.
        #expect(store.idsNeedingUpload.isEmpty)
    }
}
