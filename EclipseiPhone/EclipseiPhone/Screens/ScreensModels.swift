//
//  ScreensModels.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation

// The shapes the Eclipse Screens server sends (`src/shared/api.ts` in the
// eclipse-screens repo). Only the fields this app uses are read, and anything
// newer than the server that answers is optional, so an older copy still works.

/// One stored picture or video.
struct ScreensMedia: Decodable, Equatable {
    let id: String
    let name: String
    /// "picture" or "video".
    let kind: String
    /// Where to download it, e.g. `/api/files/abc`.
    let url: String
    /// A small picture for a video, e.g. `/api/files/abc/thumb?v=2`.
    let thumb: String?

    /// The address of a still picture for this item, or `nil` for a video without one.
    var stillPath: String? {
        thumb ?? (kind == "picture" ? url : nil)
    }
}

/// A notification a screen should be showing.
struct ScreensNotice: Decodable, Equatable {
    let id: String
    let text: String
    /// Whether the box says it has put it up.
    let shown: Bool?
}

/// What the box says is on its screen.
enum ScreensShowing: String, Decodable {
    case menu, screensaver, playing, blackout
}

/// A screen as listed.
struct ScreenSummary: Decodable, Equatable {
    let id: String
    let name: String
    let online: Bool
    /// Milliseconds since 1970, or nil if the box never checked in.
    let lastSeen: Double?
    let nowPlaying: ScreensMedia?
    private let showingValue: String?
    let notice: ScreensNotice?

    /// Nil from an older player, or for a word this build does not know.
    var showing: ScreensShowing? { showingValue.flatMap(ScreensShowing.init(rawValue:)) }

    enum CodingKeys: String, CodingKey {
        case id, name, online, lastSeen, nowPlaying, notice
        case showingValue = "showing"
    }

    init(
        id: String, name: String, online: Bool, lastSeen: Double? = nil,
        nowPlaying: ScreensMedia? = nil, showing: ScreensShowing? = nil,
        notice: ScreensNotice? = nil
    ) {
        self.id = id
        self.name = name
        self.online = online
        self.lastSeen = lastSeen
        self.nowPlaying = nowPlaying
        self.showingValue = showing?.rawValue
        self.notice = notice
    }
}

/// One screen with what it was last sent.
struct ScreenDetail: Decodable, Equatable {
    struct Program: Decodable, Equatable {
        struct Playlist: Decodable, Equatable {
            let id: String
            let items: [Item]
        }
        struct Item: Decodable, Equatable {
            /// This row's own id.
            let itemId: String
            /// The file's id: what "play this now" names.
            let id: String
            let name: String
            let kind: String
            let url: String
            let thumb: String?

            var media: ScreensMedia {
                ScreensMedia(id: id, name: name, kind: kind, url: url, thumb: thumb)
            }
        }
        let menuPlaylistId: String?
        let playlists: [Playlist]
    }

    let summary: ScreenSummary
    let live: Program?

    enum CodingKeys: String, CodingKey { case live }

    init(summary: ScreenSummary, live: Program?) {
        self.summary = summary
        self.live = live
    }

    init(from decoder: Decoder) throws {
        summary = try ScreenSummary(from: decoder)
        live = try decoder.container(keyedBy: CodingKeys.self)
            .decodeIfPresent(Program.self, forKey: .live)
    }

    /// What people can pick on this TV: its Menu list as last published.
    /// Empty for a screen with no menu.
    var menuItems: [Program.Item] {
        guard let live, let menuId = live.menuPlaylistId else { return [] }
        return live.playlists.first { $0.id == menuId }?.items ?? []
    }
}

/// A message written ahead of time.
struct ScreensSavedMessage: Decodable, Equatable {
    let id: String
    let text: String
}

/// Everything a remote can ask of a box.
enum ScreensRemoteCommand: Equatable {
    case up, down, previous, next, pause, back
    case blackout
    /// Play one of the items on the screen's menu, by file id.
    case play(fileId: String)

    /// The word the server expects.
    var wireValue: String {
        switch self {
        case .up: return "up"
        case .down: return "down"
        case .previous: return "previous"
        case .next: return "next"
        case .pause: return "pause"
        case .back: return "back"
        case .blackout: return "blackout"
        case .play(let fileId): return "play:\(fileId)"
        }
    }
}

/// How long a notification stays up.
enum ScreensNoticeDuration: Equatable, CaseIterable {
    case thirtySeconds, oneMinute, fiveMinutes, untilCleared

    /// Seconds, or nil for "until cleared".
    var seconds: Int? {
        switch self {
        case .thirtySeconds: return 30
        case .oneMinute: return 60
        case .fiveMinutes: return 300
        case .untilCleared: return nil
        }
    }

    var title: String {
        switch self {
        case .thirtySeconds: return "30 Seconds"
        case .oneMinute: return "1 Minute"
        case .fiveMinutes: return "5 Minutes"
        case .untilCleared: return "Until Cleared"
        }
    }
}

/// The words the pages use for a screen's state. Same words as the website.
enum ScreensText {

    /// The longest notification the server keeps.
    static let maxNoticeLength = 140

    /// What the box says it is showing, in a few words.
    static func showing(_ screen: ScreenSummary) -> String {
        switch screen.showing {
        case .menu: return "On the menu"
        case .screensaver: return "Screensaver"
        case .blackout: return "Blackout"
        case .playing, .none:
            if let name = screen.nowPlaying?.name { return "Playing \(name)" }
            return "Connected"
        }
    }

    /// The line under a screen's name in the list.
    static func status(_ screen: ScreenSummary, now: Date = Date()) -> String {
        guard screen.online else {
            guard let lastSeen = screen.lastSeen else { return "Offline · never connected" }
            let seen = Date(timeIntervalSince1970: lastSeen / 1000)
            return "Offline · last seen \(ago(from: seen, to: now))"
        }
        return showing(screen)
    }

    /// The line at the top of the remote.
    static func remoteStatus(_ screen: ScreenSummary, ready: Bool) -> String {
        if !screen.online { return "This screen is offline." }
        if !ready { return "Connecting to the TV…" }
        return showing(screen)
    }

    /// "just now", "5 minutes ago", "3 hours ago", "2 days ago".
    static func ago(from date: Date, to now: Date) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        if seconds < 60 { return "just now" }
        let minutes = Int(seconds / 60)
        if minutes < 60 { return minutes == 1 ? "1 minute ago" : "\(minutes) minutes ago" }
        let hours = minutes / 60
        if hours < 24 { return hours == 1 ? "1 hour ago" : "\(hours) hours ago" }
        let days = hours / 24
        return days == 1 ? "1 day ago" : "\(days) days ago"
    }

    /// A notification's text as the server will keep it: one line, trimmed, at most 140 characters.
    static func cleanNotice(_ text: String) -> String {
        let oneLine = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return String(oneLine.prefix(maxNoticeLength))
    }
}
