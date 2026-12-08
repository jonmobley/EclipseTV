//
//  LivePollStore.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation
import LivePollKit
import os.log

/// Persists per-Show Live Poll cards as JSON metadata in UserDefaults.
@MainActor
final class LivePollStore {

    static let shared = LivePollStore()

    /// Posted when Live Poll cards change.
    static let didChangeNotification = Notification.Name("LivePollStore.didChange")

    private(set) var polls: [ShowLivePoll] = []

    private let defaults: UserDefaults
    private let itemsKey = "EclipseTV.livePolls.items"
    private let syncedIdsKey = "EclipseTV.livePolls.syncedIds"
    private var syncedIds: Set<String> = []
    private let logger = Logger(
        subsystem: "com.eclipseapp.ios",
        category: "LivePollStore"
    )

    private var didDropLegacy = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        load()
    }

    // MARK: - Queries

    /// Cards belonging to `showId`, oldest first (surface append order).
    func polls(forShowId showId: UUID) -> [ShowLivePoll] {
        polls.filter { $0.showId == showId }
    }

    /// Card with `id`, if any.
    func poll(id: UUID) -> ShowLivePoll? {
        polls.first { $0.id == id }
    }

    // MARK: - Mutations

    /// Creates a card from a QuestPoll deck and appends it to the Show surface.
    @discardableResult
    func create(
        pollId: String,
        title: String,
        questionCount: Int,
        showId: UUID
    ) -> ShowLivePoll {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let item = ShowLivePoll(
            showId: showId,
            pollId: pollId,
            title: trimmedTitle.isEmpty ? "Poll" : trimmedTitle,
            questionCount: questionCount
        )
        polls.append(item)
        persist()
        LocalAlbumStore.shared.addLivePoll(item.id, toAlbumId: showId)
        scheduleSaveIfNeeded(id: item.id)
        return item
    }

    /// Creates an Audience Q&A card and appends it to the Show surface.
    @discardableResult
    func createQA(showId: UUID) -> ShowLivePoll {
        create(pollId: ShowLivePoll.qaPollId, title: "Q&A", questionCount: 1, showId: showId)
    }

    /// Rebinds an existing card to another account deck.
    func replace(id: UUID, with summary: LivePollDeckSummary) {
        guard let index = polls.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = summary.title.trimmingCharacters(in: .whitespacesAndNewlines)
        polls[index].pollId = summary.id
        polls[index].title = trimmed.isEmpty ? "Poll" : trimmed
        polls[index].questionCount = max(summary.questionCount, 1)
        persist()
        scheduleSaveIfNeeded(id: id)
    }

    /// Updates a card's cached title / length from polls.eclipseapp.com (the deck
    /// may have been edited there). No-op when nothing changed.
    func refresh(id: UUID, title: String, questionCount: Int) {
        guard let index = polls.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let newTitle = trimmed.isEmpty ? polls[index].title : trimmed
        let newCount = max(questionCount, 1)
        guard polls[index].title != newTitle || polls[index].questionCount != newCount else {
            return
        }
        polls[index].title = newTitle
        polls[index].questionCount = newCount
        persist()
        scheduleSaveIfNeeded(id: id)
    }

    private var lastWebRefreshAt: Date?

    /// Whether a polls.eclipseapp.com refresh is due (once a minute).
    func shouldRefreshFromWeb(now: Date = Date()) -> Bool {
        guard let lastWebRefreshAt else { return true }
        return now.timeIntervalSince(lastWebRefreshAt) >= 60
    }

    /// Marks a polls.eclipseapp.com refresh as started.
    func didStartWebRefresh(now: Date = Date()) {
        lastWebRefreshAt = now
    }

    /// Refreshes every card pointing at a deck in `summaries`.
    func refresh(from summaries: [LivePollDeckSummary]) {
        let byId = Dictionary(summaries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for poll in polls {
            guard let summary = byId[poll.pollId] else { continue }
            refresh(id: poll.id, title: summary.title, questionCount: summary.questionCount)
        }
    }

    /// Deletes the card with `id` when present.
    func delete(id: UUID) {
        guard let item = polls.first(where: { $0.id == id }) else { return }
        polls.removeAll { $0.id == id }
        MediaNoteStore.clear(forId: id.uuidString)
        syncedIds.remove(id.uuidString)
        persist()
        LocalAlbumStore.shared.removeLivePoll(id, fromAlbumId: item.showId)
        guard !EclipseSyncController.shared.isApplyingRemote else { return }
        EclipseSyncController.shared.backend.scheduleLivePollDelete(id: id)
    }

    /// Purges after a CloudKit tombstone without echoing a delete.
    func purgeRemote(id: UUID) {
        guard polls.contains(where: { $0.id == id }) else { return }
        polls.removeAll { $0.id == id }
        syncedIds.remove(id.uuidString)
        persist()
    }

    /// Inserts or replaces a card that arrived from iCloud.
    func applyRemote(_ item: ShowLivePoll) {
        if let index = polls.firstIndex(where: { $0.id == item.id }) {
            polls[index] = item
        } else {
            polls.append(item)
        }
        syncedIds.insert(item.id.uuidString)
        persist()
    }

    /// Records that the backend accepted this card's upload.
    /// Forgets every upload acknowledgement (zone loss, iCloud account switch).
    func markAllNeedsUpload() {
        guard !syncedIds.isEmpty else { return }
        syncedIds.removeAll()
        defaults.set(Array(syncedIds), forKey: syncedIdsKey)
    }

    func markSynced(id: UUID) {
        guard !syncedIds.contains(id.uuidString) else { return }
        syncedIds.insert(id.uuidString)
        defaults.set(Array(syncedIds), forKey: syncedIdsKey)
    }

    /// Cards the server has not acknowledged yet.
    var idsNeedingUpload: [UUID] {
        polls.filter { !syncedIds.contains($0.id.uuidString) }.map(\.id)
    }

    /// Deletes every card belonging to `showId`.
    ///
    /// The cards are removed from iCloud too, so a deleted Show leaves no
    /// poll cards behind for other devices to keep downloading. A Show that
    /// was deleted on another device arrives with its own removals.
    func deleteAll(forShowId showId: UUID) {
        let removed = polls.filter { $0.showId == showId }
        guard !removed.isEmpty else { return }
        polls.removeAll { $0.showId == showId }
        for item in removed {
            MediaNoteStore.clear(forId: item.id.uuidString)
            syncedIds.remove(item.id.uuidString)
        }
        persist()
        guard !EclipseSyncController.shared.isApplyingRemote else { return }
        for item in removed {
            EclipseSyncController.shared.backend.scheduleLivePollDelete(id: item.id)
        }
    }

    /// Drops retired singleton `__eclipse.tool.livePoll` tokens (no pollId).
    func dropLegacyToolTokensIfNeeded() {
        guard defaults === UserDefaults.standard, !didDropLegacy else { return }
        didDropLegacy = true
        for album in LocalAlbumStore.shared.albums {
            LocalAlbumStore.shared.dropLegacyLivePollTool(albumId: album.id)
        }
    }

    // MARK: - Persistence

    private func load() {
        syncedIds = Set(defaults.stringArray(forKey: syncedIdsKey) ?? [])
        polls = SalvagingListDecoder.decodeList(
            ShowLivePoll.self,
            forKey: itemsKey,
            from: defaults,
            logger: logger
        ).elements
    }

    private func scheduleSaveIfNeeded(id: UUID) {
        guard !EclipseSyncController.shared.isApplyingRemote else { return }
        EclipseSyncController.shared.backend.scheduleLivePollSave(id: id)
    }

    private func persist() {
        do {
            let data = try JSONEncoder().encode(polls)
            defaults.set(data, forKey: itemsKey)
            defaults.set(Array(syncedIds), forKey: syncedIdsKey)
            NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
        } catch {
            logger.error("Failed to encode live polls: \(error.localizedDescription)")
        }
    }
}
