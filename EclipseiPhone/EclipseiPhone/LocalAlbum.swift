//
//  LocalAlbum.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation

/// A user-created on-device album that groups media by library item id.
struct LocalAlbum: Codable, Equatable, Identifiable, Hashable {
    let id: UUID
    var name: String
    /// Media ids (`LibraryItemDTO.id`), website ids (`WebPage.id.uuidString`),
    /// and PDF ids (`SavedPDF.id.uuidString`) in membership order (cover / sync).
    /// Tools never appear here.
    var itemIds: [String]
    /// Preferred cover media id; falls back to the first item when nil/missing.
    var coverId: String?
    /// Display Mode this album belongs to (home grid + media bucket).
    var orientation: ExternalOutputOrientation
    /// This Show's own custom screen shape (Landscape only); nil = standard full
    /// screen. Applied to the output when the Show opens.
    var screenSize: ShowScreenSize?
    let createdAt: Date
    /// Last time the user opened this Show; drives Home “Last opened …” copy.
    var lastOpenedAt: Date?
    /// Ordered Show grid: tool tokens, member ids, slideshow / countdown /
    /// Live Poll tokens. `nil` = default tools, then members, then those tiles.
    var surfaceIds: [String]?
    /// Settings → Card Titles: every card in the Show draws its name over the
    /// thumbnail. Default on; syncs with the Mac's Show Settings.
    var cardTitlesShown: Bool
    /// Membership ids removed locally — CloudKit union merge subtracts these.
    var deletedItemIds: [String]
    /// Surface ids removed locally (tools / slideshow / countdown / Live Poll).
    var deletedSurfaceIds: [String]

    /// Creates an empty album with `name` in `orientation`.
    init(
        id: UUID = UUID(),
        name: String,
        itemIds: [String] = [],
        coverId: String? = nil,
        orientation: ExternalOutputOrientation = .landscape,
        screenSize: ShowScreenSize? = nil,
        createdAt: Date = Date(),
        lastOpenedAt: Date? = nil,
        surfaceIds: [String]? = nil,
        cardTitlesShown: Bool = true,
        deletedItemIds: [String] = [],
        deletedSurfaceIds: [String] = []
    ) {
        self.id = id
        self.name = name
        self.itemIds = itemIds
        self.coverId = coverId
        self.orientation = orientation
        self.screenSize = screenSize
        self.createdAt = createdAt
        self.lastOpenedAt = lastOpenedAt
        self.surfaceIds = surfaceIds
        self.cardTitlesShown = cardTitlesShown
        self.deletedItemIds = deletedItemIds
        self.deletedSurfaceIds = deletedSurfaceIds
    }

    /// Effective cover id for thumbnail display.
    var resolvedCoverId: String? {
        if let coverId, itemIds.contains(coverId) { return coverId }
        return itemIds.first
    }

    /// Grid order for this Show (tools + members). Slideshow / countdown /
    /// Live Poll tokens already on `surfaceIds` are kept; missing ones are not
    /// invented here.
    var resolvedSurfaceIds: [String] {
        resolvedSurfaceIds(slideshowIds: nil, countdownIds: nil, livePollIds: nil)
    }

    /// Grid order including slideshow / countdown / Live Poll tokens
    /// (appended when those id lists are non-nil and missing).
    func resolvedSurfaceIds(
        slideshowIds: [String]?,
        countdownIds: [String]? = nil,
        livePollIds: [String]? = nil
    ) -> [String] {
        Self.sanitizedSurface(
            surfaceIds ?? (ShowToolToken.all + itemIds),
            itemIds: itemIds,
            slideshowIds: slideshowIds,
            countdownIds: countdownIds,
            livePollIds: livePollIds
        )
    }

    /// Tool tokens not currently on the surface (for the + menu restore section).
    var missingToolTokens: [String] {
        let present = Set(resolvedSurfaceIds.filter(ShowToolToken.isTool))
        return ShowToolToken.addable.filter { !present.contains($0) }
    }

    /// Opt-in tools (PTZ Camera) this Show doesn't have yet, for the + menu.
    var addableOptionalToolTokens: [String] {
        let present = Set(resolvedSurfaceIds)
        return ShowToolToken.optional.filter { !present.contains($0) }
    }

    /// Drops unknown tools and stale members; appends missing members / tiles.
    ///
    /// When slideshow / countdown / livePoll id lists are nil, those tokens
    /// already on `surface` are kept but none are appended. When non-nil, only
    /// those tokens are kept, then any missing ones are appended.
    static func sanitizedSurface(
        _ surface: [String],
        itemIds: [String],
        slideshowIds: [String]? = nil,
        countdownIds: [String]? = nil,
        livePollIds: [String]? = nil
    ) -> [String] {
        let memberSet = Set(itemIds)
        let slideshowSet = slideshowIds.map(Set.init)
        let countdownSet = countdownIds.map(Set.init)
        let livePollSet = livePollIds.map(Set.init)
        var seen = Set<String>()
        var result: [String] = []
        for id in surface {
            guard shouldKeepSurfaceId(
                id,
                members: memberSet,
                slideshows: slideshowSet,
                countdowns: countdownSet,
                livePolls: livePollSet
            ), seen.insert(id).inserted else { continue }
            result.append(id)
        }
        for id in itemIds where seen.insert(id).inserted {
            result.append(id)
        }
        if let slideshowIds {
            for id in slideshowIds where seen.insert(id).inserted {
                result.append(id)
            }
        }
        if let countdownIds {
            for id in countdownIds where seen.insert(id).inserted {
                result.append(id)
            }
        }
        if let livePollIds {
            for id in livePollIds where seen.insert(id).inserted {
                result.append(id)
            }
        }
        return result
    }

    private static func shouldKeepSurfaceId(
        _ id: String,
        members: Set<String>,
        slideshows: Set<String>?,
        countdowns: Set<String>?,
        livePolls: Set<String>?
    ) -> Bool {
        if ShowToolToken.isTool(id) { return true }
        // A tool from a newer Eclipse this build doesn't know yet: keep it rather than
        // strip it from a synced Show.
        if id.hasPrefix(ShowToolToken.prefix), !ShowToolToken.retired.contains(id) { return true }
        if id == ShowCountdownToken.legacyTool { return true }
        if id == ShowLivePollToken.legacyTool { return true }
        // Template cards sync as their own records and may land after the Show:
        // keep the token like a tool; the grid shows "Syncing…" until it arrives.
        if ShowTemplateToken.isTemplate(id) { return true }
        if members.contains(id) { return true }
        if ShowSlideshowToken.isSlideshow(id) {
            if let slideshows { return slideshows.contains(id) }
            return true
        }
        if ShowCountdownToken.isCountdown(id) {
            if let countdowns { return countdowns.contains(id) }
            return true
        }
        if ShowLivePollToken.isLivePoll(id) {
            if let livePolls { return livePolls.contains(id) }
            return true
        }
        return false
    }

    // MARK: - Codable

    private enum CodingKeys: String, CodingKey {
        case id, name, itemIds, coverId, orientation, createdAt, lastOpenedAt, surfaceIds
        case previewsWhenDisconnected, cardTitlesShown, deletedItemIds, deletedSurfaceIds
        case screenSize
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        itemIds = try c.decode([String].self, forKey: .itemIds)
        coverId = try c.decodeIfPresent(String.self, forKey: .coverId)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        lastOpenedAt = try c.decodeIfPresent(Date.self, forKey: .lastOpenedAt)
        surfaceIds = try c.decodeIfPresent([String].self, forKey: .surfaceIds)
        cardTitlesShown = try c.decodeIfPresent(Bool.self, forKey: .cardTitlesShown) ?? true
        deletedItemIds = try c.decodeIfPresent([String].self, forKey: .deletedItemIds) ?? []
        deletedSurfaceIds = try c.decodeIfPresent(
            [String].self, forKey: .deletedSurfaceIds
        ) ?? []
        // Pre-mode albums land in Landscape (app default).
        let raw = try c.decodeIfPresent(String.self, forKey: .orientation)
        orientation = ExternalOutputOrientation.resolved(fromStored: raw)
        // A size that fails to decode (edges too small) reads as standard.
        let size = try? c.decodeIfPresent(ShowScreenSize.self, forKey: .screenSize)
        screenSize = size.flatMap { ShowScreenSize(width: $0.width, height: $0.height) }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(itemIds, forKey: .itemIds)
        try c.encodeIfPresent(coverId, forKey: .coverId)
        try c.encode(orientation.rawValue, forKey: .orientation)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encodeIfPresent(lastOpenedAt, forKey: .lastOpenedAt)
        try c.encodeIfPresent(surfaceIds, forKey: .surfaceIds)
        // Practice Mode is always on (2026-11-25). Builds before that still read
        // this key as the old per-Show switch, so keep telling them "on".
        try c.encode(true, forKey: .previewsWhenDisconnected)
        try c.encode(cardTitlesShown, forKey: .cardTitlesShown)
        try c.encode(deletedItemIds, forKey: .deletedItemIds)
        try c.encode(deletedSurfaceIds, forKey: .deletedSurfaceIds)
        try c.encodeIfPresent(screenSize, forKey: .screenSize)
    }

    /// Recency caption for Home tiles and Show lists, naming the event it measures:
    /// `Opened 3hrs ago`, or `Created 2 months ago` for a Show never opened here.
    var lastOpenedSubtitle: String {
        if let lastOpenedAt {
            return Self.eventSubtitle("Opened", Self.compactRelativeOpenString(for: lastOpenedAt))
        }
        return Self.eventSubtitle("Created", Self.compactRelativeOpenString(for: createdAt))
    }

    /// `Opened` + `3hrs ago` → `Opened 3hrs ago`; `Just now` / `Yesterday` read lowercased.
    static func eventSubtitle(_ event: String, _ relative: String) -> String {
        let reads = relative == "Just now" || relative == "Yesterday"
            ? relative.lowercased()
            : relative
        return "\(event) \(reads)"
    }

    /// The later of two optional dates (nil only when both are nil).
    static func latest(_ a: Date?, _ b: Date?) -> Date? {
        switch (a, b) {
        case let (a?, b?): return max(a, b)
        default: return a ?? b
        }
    }

    /// Formats `date` as a short relative string for Home/Show lists.
    static func compactRelativeOpenString(
        for date: Date,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> String {
        let interval = max(0, now.timeIntervalSince(date))
        if interval < 60 { return "Just now" }

        if calendar.isDateInYesterday(date) { return "Yesterday" }

        if calendar.isDate(date, inSameDayAs: now) || interval < 24 * 3600 {
            let hours = Int(interval / 3600)
            if hours < 1 {
                let minutes = max(1, Int(interval / 60))
                return minutes == 1 ? "1min ago" : "\(minutes)mins ago"
            }
            return hours == 1 ? "1hr ago" : "\(hours)hrs ago"
        }

        let days = calendar.dateComponents([.day], from: date, to: now).day ?? 0
        if days < 7 {
            return days <= 1 ? "1 day ago" : "\(days) days ago"
        }

        let weeks = days / 7
        if weeks < 5 {
            return weeks == 1 ? "1 week ago" : "\(weeks) weeks ago"
        }

        let months = calendar.dateComponents([.month], from: date, to: now).month ?? 0
        if months < 12 {
            return months <= 1 ? "1 month ago" : "\(months) months ago"
        }

        let years = max(1, calendar.dateComponents([.year], from: date, to: now).year ?? 1)
        return years == 1 ? "1 year ago" : "\(years) years ago"
    }
}
