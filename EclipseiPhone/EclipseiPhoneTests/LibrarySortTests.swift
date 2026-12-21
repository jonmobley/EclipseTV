//
//  LibrarySortTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation
import Testing
@testable import EclipseiPhone

struct LibrarySortTests {

    private func entry(
        _ value: String, title: String? = nil, added: TimeInterval? = nil
    ) -> LibrarySort.Entry<String> {
        LibrarySort.Entry(
            value: value, title: title,
            addedAt: added.map { Date(timeIntervalSince1970: $0) }
        )
    }

    @Test func standardKeepsTheStoredOrder() {
        let entries = [entry("b", title: "Zed", added: 1), entry("a", title: "Alpha", added: 9)]
        #expect(LibrarySort.standard.sorted(entries) == ["b", "a"])
    }

    @Test func recentlyAddedPutsNewestFirstAndUndatedLast() {
        let entries = [
            entry("old", added: 10), entry("tvOnly1"), entry("new", added: 30),
            entry("tvOnly2"), entry("mid", added: 20)
        ]
        #expect(LibrarySort.recentlyAdded.sorted(entries)
            == ["new", "mid", "old", "tvOnly1", "tvOnly2"])
    }

    @Test func titlePutsNamedItemsFirstInNaturalOrder() {
        let entries = [
            entry("untitled1"), entry("ten", title: "Slide 10"), entry("two", title: "slide 2"),
            entry("untitled2"), entry("family", title: "Family")
        ]
        #expect(LibrarySort.title.sorted(entries)
            == ["family", "two", "ten", "untitled1", "untitled2"])
    }

    @Test func tiesKeepTheStoredOrder() {
        let entries = [entry("first", title: "Same", added: 5), entry("second", title: "Same", added: 5)]
        #expect(LibrarySort.title.sorted(entries) == ["first", "second"])
        #expect(LibrarySort.recentlyAdded.sorted(entries) == ["first", "second"])
    }

    @Test func choiceIsRememberedAndDefaultsToStandard() throws {
        let name = "LibrarySortTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(LibrarySort.stored(in: defaults) == .standard)
        LibrarySort.store(.title, in: defaults)
        #expect(LibrarySort.stored(in: defaults) == .title)
    }
}
