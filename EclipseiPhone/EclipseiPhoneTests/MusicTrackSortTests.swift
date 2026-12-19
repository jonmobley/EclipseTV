//
//  MusicTrackSortTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Testing
import Foundation
@testable import EclipseiPhone

struct MusicTrackSortTests {

    private static func track(_ title: String, added: TimeInterval, length: TimeInterval) -> AudioTrack {
        AudioTrack(
            title: title,
            duration: length,
            fileExtension: "mp3",
            createdAt: Date(timeIntervalSinceReferenceDate: added)
        )
    }

    /// Stored library order, as the user arranged it by hand. Made once: each
    /// `AudioTrack` gets a new id, so rebuilding the list would never compare equal.
    private let library: [AudioTrack] = [
        track("Stayin' Alive", added: 300, length: 282),
        track("boogie", added: 100, length: 215),
        track("Avengers Theme", added: 400, length: 120),
        track("Track 10", added: 200, length: 198),
        track("Track 2", added: 500, length: 198)
    ]

    private func titles(_ sort: MusicTrackSort) -> [String] {
        sort.sorted(library).map(\.title)
    }

    @Test func customOrderIsTheStoredOrder() {
        #expect(MusicTrackSort.custom.sorted(library) == library)
    }

    @Test func titleSortIgnoresCaseAndReadsNumbersAsNumbers() {
        #expect(titles(.title) == [
            "Avengers Theme", "boogie", "Stayin' Alive", "Track 2", "Track 10"
        ])
    }

    @Test func recentlyAddedPutsTheNewestFirst() {
        #expect(titles(.recentlyAdded) == [
            "Track 2", "Avengers Theme", "Stayin' Alive", "Track 10", "boogie"
        ])
    }

    @Test func lengthPutsTheShortestFirstAndTiesKeepStoredOrder() {
        #expect(titles(.length) == [
            "Avengers Theme", "Track 10", "Track 2", "boogie", "Stayin' Alive"
        ])
    }

    @Test func sortingNeverDropsOrRepeatsASong() {
        for sort in MusicTrackSort.allCases {
            #expect(Set(sort.sorted(library).map(\.id)) == Set(library.map(\.id)))
            #expect(sort.sorted(library).count == library.count)
        }
    }

    @Test func onlyCustomOrderCanBeRearranged() {
        #expect(MusicTrackSort.allCases.filter(\.allowsManualOrder) == [.custom])
    }

    @Test func choiceIsRememberedAndStartsAsCustomOrder() throws {
        let name = "MusicTrackSortTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }

        #expect(MusicTrackSort.stored(in: defaults) == .custom)
        MusicTrackSort.store(.length, in: defaults)
        #expect(MusicTrackSort.stored(in: defaults) == .length)
        defaults.set("someFutureSort", forKey: MusicTrackSort.defaultsKey)
        #expect(MusicTrackSort.stored(in: defaults) == .custom)
    }
}
