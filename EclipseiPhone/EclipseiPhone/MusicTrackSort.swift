//
//  MusicTrackSort.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation

/// How the Music page lists its Tracks (and so the order "play all" follows).
///
/// `custom` is the stored library order: newest import first unless the user moved
/// songs with Edit Order. The others only change what is shown and played; they never
/// rewrite the stored order, so switching back to Custom Order restores it.
enum MusicTrackSort: String, CaseIterable {
    case custom
    case title
    case recentlyAdded
    case length

    static let defaultsKey = "EclipseTV.music.trackSort"
    static let didChangeNotification = Notification.Name("MusicTrackSort.didChange")

    /// The choice remembered on this phone (Custom Order until one is picked).
    static var current: MusicTrackSort {
        get { stored(in: .standard) }
        set {
            guard newValue != current else { return }
            store(newValue, in: .standard)
            NotificationCenter.default.post(name: didChangeNotification, object: nil)
        }
    }

    static func stored(in defaults: UserDefaults) -> MusicTrackSort {
        defaults.string(forKey: defaultsKey).flatMap(MusicTrackSort.init(rawValue:)) ?? .custom
    }

    static func store(_ sort: MusicTrackSort, in defaults: UserDefaults) {
        defaults.set(sort.rawValue, forKey: defaultsKey)
    }

    /// Menu wording.
    var title: String {
        switch self {
        case .custom: return "Custom Order"
        case .title: return "Title (A–Z)"
        case .recentlyAdded: return "Recently Added"
        case .length: return "Length"
        }
    }

    /// Short wording for the button on the Tracks heading.
    var shortTitle: String {
        switch self {
        case .custom: return "Custom"
        case .title: return "Title"
        case .recentlyAdded: return "Recent"
        case .length: return "Length"
        }
    }

    /// Only the hand-set order can be rearranged by dragging.
    var allowsManualOrder: Bool { self == .custom }

    /// `tracks` (in stored library order) in this sort's order. Songs that tie keep
    /// their stored order, so the list never shuffles between reloads.
    func sorted(_ tracks: [AudioTrack]) -> [AudioTrack] {
        let precedes: (AudioTrack, AudioTrack) -> Bool?
        switch self {
        case .custom:
            return tracks
        case .title:
            precedes = { a, b in
                let order = a.title.localizedStandardCompare(b.title)
                return order == .orderedSame ? nil : order == .orderedAscending
            }
        case .recentlyAdded:
            precedes = { a, b in
                a.createdAt == b.createdAt ? nil : a.createdAt > b.createdAt
            }
        case .length:
            precedes = { a, b in
                a.duration == b.duration ? nil : a.duration < b.duration
            }
        }
        return tracks.enumerated().sorted { lhs, rhs in
            precedes(lhs.element, rhs.element) ?? (lhs.offset < rhs.offset)
        }.map(\.element)
    }
}
