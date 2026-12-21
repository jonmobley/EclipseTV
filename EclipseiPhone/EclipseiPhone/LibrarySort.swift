//
//  LibrarySort.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation

/// How the Library page lists its items.
///
/// `standard` is the stored library order (photos and videos, then PDFs), as the page
/// always listed them. The others only change what is shown; nothing stored is
/// rewritten, so switching back restores the standard order.
enum LibrarySort: String, CaseIterable {
    case standard
    case recentlyAdded
    case title

    static let defaultsKey = "EclipseTV.library.sort"

    /// The choice remembered on this phone (Library Order until one is picked).
    static func stored(in defaults: UserDefaults = .standard) -> LibrarySort {
        defaults.string(forKey: defaultsKey).flatMap(LibrarySort.init(rawValue:)) ?? .standard
    }

    static func store(_ sort: LibrarySort, in defaults: UserDefaults = .standard) {
        defaults.set(sort.rawValue, forKey: defaultsKey)
    }

    /// Menu wording.
    var title: String {
        switch self {
        case .standard: return "Library Order"
        case .recentlyAdded: return "Recently Added"
        case .title: return "Title (A–Z)"
        }
    }

    /// What the rules need to know about one listed item.
    struct Entry<Value> {
        let value: Value
        /// The name a person gave it (a PDF's title, a photo's or video's own title).
        /// Nil for untitled media: a file name is not something to alphabetise by.
        let title: String?
        /// When it arrived on this phone, where that is known.
        let addedAt: Date?
    }

    /// `entries` (in standard order) in this sort's order. Items that tie keep their
    /// standard order, so the grid never shuffles between reloads.
    ///
    /// Recently Added: newest first; items with no known date follow, in standard
    /// order. Title: named items A–Z, then unnamed ones in standard order.
    func sorted<Value>(_ entries: [Entry<Value>]) -> [Value] {
        let precedes: (Entry<Value>, Entry<Value>) -> Bool?
        switch self {
        case .standard:
            return entries.map(\.value)
        case .recentlyAdded:
            precedes = { a, b in
                switch (a.addedAt, b.addedAt) {
                case let (x?, y?): return x == y ? nil : x > y
                case (_?, nil): return true
                case (nil, _?): return false
                case (nil, nil): return nil
                }
            }
        case .title:
            precedes = { a, b in
                switch (a.title, b.title) {
                case let (x?, y?):
                    let order = x.localizedStandardCompare(y)
                    return order == .orderedSame ? nil : order == .orderedAscending
                case (_?, nil): return true
                case (nil, _?): return false
                case (nil, nil): return nil
                }
            }
        }
        return entries.enumerated()
            .sorted { a, b in precedes(a.element, b.element) ?? (a.offset < b.offset) }
            .map(\.element.value)
    }
}
