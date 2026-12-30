//
//  LocalAlbumStore.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation
import os.log

/// Persists user-created local albums as JSON metadata in UserDefaults.
@MainActor
final class LocalAlbumStore {

    static let shared = LocalAlbumStore()

    /// Posted when the albums list or membership changes.
    static let didChangeNotification = Notification.Name("LocalAlbumStore.didChange")
    /// `userInfo` key for the album id that triggered a change, when known.
    static let changedAlbumIdKey = "changedAlbumId"
    /// `userInfo` key set (true) when only what Home shows changed, not the Show
    /// itself (hidden for a pending delete, or put back by Undo): nothing to sync.
    static let visibilityOnlyKey = "visibilityOnly"

    enum StoreError: LocalizedError {
        case emptyName
        case nameTaken

        var errorDescription: String? {
            switch self {
            case .emptyName: return "Enter a name for the Show."
            case .nameTaken: return "Already taken"
            }
        }
    }

    private(set) var albums: [LocalAlbum] = []

    /// Shows hidden while their delete waits for Undo, with where they sat in `albums`.
    /// They stay saved on disk (so a crash keeps them) and are never synced as deleted.
    private var pendingDeletes: [UUID: (album: LocalAlbum, index: Int)] = [:]

    private let defaults: UserDefaults
    private let itemsKey = "EclipseTV.localAlbums.items"
    private let logger = Logger(subsystem: "com.eclipseapp.ios", category: "LocalAlbumStore")

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        load()
    }

    // MARK: - Mutations

    /// Albums that belong to the active Display Mode.
    var albumsForCurrentMode: [LocalAlbum] {
        let mode = ExternalOutputSettings.orientation
        return albums.filter { $0.orientation == mode }
    }

    /// Every album for cross-mode pickers: active Display Mode first, then the other.
    var albumsActiveModeFirst: [LocalAlbum] {
        let mode = ExternalOutputSettings.orientation
        return albums.filter { $0.orientation == mode }
            + albums.filter { $0.orientation != mode }
    }

    /// Creates an empty album in `orientation` and inserts it at the front.
    @discardableResult
    func create(
        name: String,
        orientation: ExternalOutputOrientation = .landscape,
        screenSize: ShowScreenSize? = nil
    ) throws -> LocalAlbum {
        guard let trimmed = UserDisplayName.normalized(name) else {
            throw StoreError.emptyName
        }
        guard !isNameTaken(trimmed) else { throw StoreError.nameTaken }
        let album = LocalAlbum(
            name: trimmed,
            orientation: orientation,
            screenSize: orientation == .landscape ? screenSize : nil,
            lastOpenedAt: Date()
        )
        albums.insert(album, at: 0)
        persist(changedAlbumId: album.id)
        scheduleShowSaveIfNeeded(album.id)
        return album
    }

    /// Moves a Show into `orientation` (e.g. Landscape ↔ Vertical).
    ///
    /// Also updates that Show's slideshows so their stored format stays aligned.
    func setOrientation(id: UUID, orientation: ExternalOutputOrientation) {
        guard let index = albums.firstIndex(where: { $0.id == id }) else { return }
        guard albums[index].orientation != orientation else { return }
        albums[index].orientation = orientation
        persist(changedAlbumId: id)
        scheduleShowSaveIfNeeded(id)
        SlideshowStore.shared.setOrientation(orientation, forShowId: id)
    }

    /// Renames the album with `id` when present.
    func rename(id: UUID, to name: String) throws {
        guard let trimmed = UserDisplayName.normalized(name) else {
            throw StoreError.emptyName
        }
        guard !isNameTaken(trimmed, excluding: id) else { throw StoreError.nameTaken }
        guard let index = albums.firstIndex(where: { $0.id == id }) else { return }
        albums[index].name = trimmed
        persist(changedAlbumId: id)
        scheduleShowSaveIfNeeded(id)
    }

    /// True when another Show already uses `name` (case-insensitive).
    /// - Parameter excluding: Album id allowed to keep this name (rename of self).
    func isNameTaken(_ name: String, excluding: UUID? = nil) -> Bool {
        guard let trimmed = UserDisplayName.normalized(name) else { return false }
        return albums.contains {
            $0.id != excluding
                && $0.name.compare(trimmed, options: [.caseInsensitive, .diacriticInsensitive])
                    == .orderedSame
        }
    }

    /// First free title: `Name`, then `Name (2)`, `Name (3)`, …
    ///
    /// Used when a joined/synced Show would collide with one already on this phone.
    func uniquifiedName(_ name: String, excluding: UUID? = nil) -> String {
        let base = UserDisplayName.normalized(name) ?? "Show"
        if !isNameTaken(base, excluding: excluding) { return base }
        var n = 2
        while n < 10_000 {
            let suffix = " (\(n))"
            let budget = max(1, UserDisplayName.maxLength - suffix.count)
            let candidate = UserDisplayName.clamp(String(base.prefix(budget)) + suffix)
            if !isNameTaken(candidate, excluding: excluding) { return candidate }
            n += 1
        }
        return UserDisplayName.clamp("\(base) \(UUID().uuidString.prefix(4))")
    }

    /// Deletes the album with `id` when present.
    func delete(id: UUID) {
        restorePendingDeleteSilently(id: id)
        let removed = albums.first(where: { $0.id == id })
        let before = albums.count
        albums.removeAll { $0.id == id }
        guard albums.count != before else { return }
        persist()
        // Prune the LWW clock here so both local deletes and remote tombstones drop
        // it; otherwise every Show ever deleted leaves a key behind forever.
        UserDefaults.standard.removeObject(
            forKey: CloudKitSchema.showModifiedKey(for: id)
        )
        if !EclipseSyncController.shared.isApplyingRemote {
            EclipseSyncController.shared.backend.scheduleShowDelete(id: id)
        }
        // Slideshows are keyed by showId, so they are unreachable once the Show is gone.
        // This has to live here rather than at the confirm-delete alerts: a Show deleted
        // on another device arrives through the sync layer, which never sees that UI.
        SlideshowStore.shared.deleteAll(forShowId: id)
        CountdownStore.shared.deleteAll(forShowId: id)
        TemplateCardStore.shared.deleteAll(forShowId: id)
        LivePollStore.shared.deleteAll(forShowId: id)
        PrompterScriptStore.shared.deleteAll(
            forShowId: id,
            // Derived from this Show's id, so every one is this Show's own script.
            extraScriptIds: ShowToolToken.prompterScriptIds(in: removed?.surfaceIds ?? [], showId: id)
        )
        for itemId in removed?.itemIds ?? [] {
            if let pageId = UUID(uuidString: itemId) {
                WebPageStore.shared.purgeRetainedIfUnused(id: pageId)
            }
        }
    }

    /// Moves `id` to the front so it leads the Recent Shows ribbon.
    func touchRecentlyOpened(id: UUID) {
        guard let index = albums.firstIndex(where: { $0.id == id }) else { return }
        var album = albums.remove(at: index)
        album.lastOpenedAt = Date()
        albums.insert(album, at: 0)
        persist(changedAlbumId: id)
    }

    /// Appends `itemId` to the album if it is not already a member.
    func add(itemId: String, toAlbumId albumId: UUID) {
        guard let index = albums.firstIndex(where: { $0.id == albumId }) else { return }
        guard !albums[index].itemIds.contains(itemId) else { return }
        albums[index].itemIds.append(itemId)
        SyncTombstones.markAdded(itemId, in: &albums[index].deletedItemIds)
        if var surface = albums[index].surfaceIds {
            if !surface.contains(itemId) { surface.append(itemId) }
            albums[index].surfaceIds = LocalAlbum.sanitizedSurface(
                surface, itemIds: albums[index].itemIds
            )
        }
        if albums[index].coverId == nil {
            albums[index].coverId = itemId
        }
        persist(changedAlbumId: albumId)
        scheduleShowSaveIfNeeded(albumId)
    }

    /// Puts `newId` where `oldId` sits in the album: the same place in the
    /// order, and the cover when the old one was. An edited slide is saved as
    /// a new picture, and this is how it takes the old one's place.
    ///
    /// - Returns: False when the album does not hold `oldId` (nothing changed).
    @discardableResult
    func replaceItem(_ oldId: String, with newId: String, inAlbumId albumId: UUID) -> Bool {
        guard let index = albums.firstIndex(where: { $0.id == albumId }),
              let slot = albums[index].itemIds.firstIndex(of: oldId),
              !albums[index].itemIds.contains(newId) else { return false }
        albums[index].itemIds[slot] = newId
        if var surface = albums[index].surfaceIds {
            if let place = surface.firstIndex(of: oldId) { surface[place] = newId }
            albums[index].surfaceIds = LocalAlbum.sanitizedSurface(
                surface, itemIds: albums[index].itemIds
            )
        }
        if albums[index].coverId == oldId { albums[index].coverId = newId }
        SyncTombstones.markRemoved(oldId, in: &albums[index].deletedItemIds)
        SyncTombstones.markAdded(newId, in: &albums[index].deletedItemIds)
        persist(changedAlbumId: albumId)
        scheduleShowSaveIfNeeded(albumId)
        return true
    }

    /// Moves a member so it sits straight after another one (a copy beside
    /// its original). Does nothing when either is not in the album.
    func move(itemId: String, after anchorId: String, inAlbumId albumId: UUID) {
        guard let index = albums.firstIndex(where: { $0.id == albumId }), itemId != anchorId,
              albums[index].itemIds.contains(itemId),
              albums[index].itemIds.contains(anchorId) else { return }
        albums[index].itemIds = Self.moving(itemId, after: anchorId, in: albums[index].itemIds)
        if let surface = albums[index].surfaceIds, surface.contains(anchorId) {
            albums[index].surfaceIds = LocalAlbum.sanitizedSurface(
                Self.moving(itemId, after: anchorId, in: surface), itemIds: albums[index].itemIds
            )
        }
        persist(changedAlbumId: albumId)
        scheduleShowSaveIfNeeded(albumId)
    }

    private static func moving(_ id: String, after anchor: String, in list: [String]) -> [String] {
        var list = list.filter { $0 != id }
        guard let place = list.firstIndex(of: anchor) else { return list + [id] }
        list.insert(id, at: place + 1)
        return list
    }

    /// Removes `itemId` from the album when present.
    func remove(itemId: String, fromAlbumId albumId: UUID) {
        guard let index = albums.firstIndex(where: { $0.id == albumId }) else { return }
        let hadMember = albums[index].itemIds.contains(itemId)
        albums[index].itemIds.removeAll { $0 == itemId }
        if var surface = albums[index].surfaceIds {
            surface.removeAll { $0 == itemId }
            albums[index].surfaceIds = LocalAlbum.sanitizedSurface(
                surface, itemIds: albums[index].itemIds
            )
        }
        if albums[index].coverId == itemId {
            albums[index].coverId = albums[index].itemIds.first
        }
        if hadMember {
            SyncTombstones.markRemoved(itemId, in: &albums[index].deletedItemIds)
        }
        persist(changedAlbumId: albumId)
        scheduleShowSaveIfNeeded(albumId)
        if let pageId = UUID(uuidString: itemId) {
            WebPageStore.shared.purgeRetainedIfUnused(id: pageId)
        }
    }

    /// Puts a Show's membership back as it was in `snapshot` (Undo after
    /// Remove): items, tools, grid order and cover. Anything removed since is
    /// marked re-added now, so the Undo beats a removal that already synced.
    func restoreMembership(from snapshot: LocalAlbum) {
        guard let index = albums.firstIndex(where: { $0.id == snapshot.id }) else { return }
        var deletedItems = albums[index].deletedItemIds
        for id in snapshot.itemIds where SyncTombstones.isRemoved(id, in: deletedItems) {
            SyncTombstones.markAdded(id, in: &deletedItems)
        }
        var deletedSurface = albums[index].deletedSurfaceIds
        for token in snapshot.resolvedSurfaceIds
        where SyncTombstones.isRemoved(token, in: deletedSurface) {
            SyncTombstones.markAdded(token, in: &deletedSurface)
        }
        albums[index].itemIds = snapshot.itemIds
        albums[index].surfaceIds = snapshot.surfaceIds
        albums[index].coverId = snapshot.coverId
        albums[index].deletedItemIds = deletedItems
        albums[index].deletedSurfaceIds = deletedSurface
        persist(changedAlbumId: snapshot.id)
        scheduleShowSaveIfNeeded(snapshot.id)
    }

    /// Replaces the album's ordered membership.
    func reorder(itemIds: [String], inAlbumId albumId: UUID) {
        guard let index = albums.firstIndex(where: { $0.id == albumId }) else { return }
        albums[index].itemIds = itemIds
        if let surface = albums[index].surfaceIds {
            albums[index].surfaceIds = LocalAlbum.sanitizedSurface(
                surface, itemIds: itemIds
            )
        }
        if let cover = albums[index].coverId, !itemIds.contains(cover) {
            albums[index].coverId = itemIds.first
        }
        persist(changedAlbumId: albumId)
        scheduleShowSaveIfNeeded(albumId)
    }

    /// Hides a tool tile from this Show (materializes surface if needed).
    func hideTool(_ token: String, albumId: UUID) {
        guard ShowToolToken.isTool(token),
              let index = albums.firstIndex(where: { $0.id == albumId }) else { return }
        materializeSurface(at: index)
        var surface = albums[index].surfaceIds ?? []
        let before = surface.count
        surface.removeAll { $0 == token }
        guard surface.count != before else { return }
        albums[index].surfaceIds = LocalAlbum.sanitizedSurface(
            surface, itemIds: albums[index].itemIds
        )
        SyncTombstones.markRemoved(token, in: &albums[index].deletedSurfaceIds)
        persist(changedAlbumId: albumId)
        scheduleShowSaveIfNeeded(albumId)
    }

    /// Restores a tool tile at the end of this Show's surface.
    func showTool(_ token: String, albumId: UUID) {
        guard ShowToolToken.isTool(token),
              let index = albums.firstIndex(where: { $0.id == albumId }) else { return }
        materializeSurface(at: index)
        var surface = albums[index].surfaceIds ?? []
        guard !surface.contains(token) else { return }
        surface.append(token)
        SyncTombstones.markAdded(token, in: &albums[index].deletedSurfaceIds)
        albums[index].surfaceIds = LocalAlbum.sanitizedSurface(
            surface, itemIds: albums[index].itemIds
        )
        persist(changedAlbumId: albumId)
        scheduleShowSaveIfNeeded(albumId)
    }

    /// Adds a Camera Preset tile for `frameId`, right after the Camera tile and any
    /// presets already beside it (or at the end when the Show has no Camera tile).
    ///
    /// - Returns: false when the Show is missing or already has this preset.
    @discardableResult
    func addCameraPreset(frameId: UUID, albumId: UUID) -> Bool {
        guard let index = albums.firstIndex(where: { $0.id == albumId }) else { return false }
        materializeSurface(at: index)
        let token = ShowCameraPresetToken.token(for: frameId)
        var surface = albums[index].surfaceIds ?? []
        guard !surface.contains(token) else { return false }
        surface.insert(token, at: Self.cameraPresetInsertIndex(in: surface))
        SyncTombstones.markAdded(token, in: &albums[index].deletedSurfaceIds)
        albums[index].surfaceIds = LocalAlbum.sanitizedSurface(
            surface, itemIds: albums[index].itemIds
        )
        persist(changedAlbumId: albumId)
        scheduleShowSaveIfNeeded(albumId)
        return true
    }

    /// Drops every Camera Preset for `frameId` (its frame was deleted).
    func removeCameraPresets(frameId: UUID) {
        let token = ShowCameraPresetToken.token(for: frameId)
        for album in albums where album.surfaceIds?.contains(token) == true {
            hideTool(token, albumId: album.id)
        }
    }

    /// Where a new preset goes: after the Camera tile and the presets that follow it.
    nonisolated static func cameraPresetInsertIndex(in surface: [String]) -> Int {
        guard var index = surface.firstIndex(of: ShowToolToken.camera) else {
            return surface.count
        }
        index += 1
        while index < surface.count, ShowCameraPresetToken.isCameraPreset(surface[index]) {
            index += 1
        }
        return index
    }

    /// Replaces the Show grid order (tools + members + slideshows).
    /// Syncs `itemIds` to member order; slideshow tokens stay on the surface only.
    func reorderSurface(_ surfaceIds: [String], albumId: UUID) {
        guard let index = albums.firstIndex(where: { $0.id == albumId }) else { return }
        let sanitized = LocalAlbum.sanitizedSurface(surfaceIds, itemIds: albums[index].itemIds)
        albums[index].surfaceIds = sanitized
        let members = sanitized.filter {
            !ShowToolToken.isTool($0)
                && !ShowSlideshowToken.isSlideshow($0)
                && !ShowCountdownToken.isCountdown($0)
                && !ShowTemplateToken.isTemplate($0)
                && !ShowLivePollToken.isLivePoll($0)
                && $0 != ShowCountdownToken.legacyTool
                && $0 != ShowLivePollToken.legacyTool
        }
        // Preserve membership set; order follows surface for members that appear.
        let memberSet = Set(albums[index].itemIds)
        let ordered = members.filter { memberSet.contains($0) }
        let orphans = albums[index].itemIds.filter { !ordered.contains($0) }
        albums[index].itemIds = ordered + orphans
        if let cover = albums[index].coverId, !albums[index].itemIds.contains(cover) {
            albums[index].coverId = albums[index].itemIds.first
        }
        persist(changedAlbumId: albumId)
        scheduleShowSaveIfNeeded(albumId)
    }

    /// Appends a slideshow tile, materializing the default surface if needed.
    func addSlideshow(_ slideshowId: UUID, toAlbumId albumId: UUID) {
        appendSurfaceToken(
            ShowSlideshowToken.token(for: slideshowId),
            toAlbumId: albumId
        )
    }

    /// Drops a slideshow tile from this Show's surface.
    func removeSlideshow(_ slideshowId: UUID, fromAlbumId albumId: UUID) {
        removeSurfaceToken(ShowSlideshowToken.token(for: slideshowId), fromAlbumId: albumId)
    }

    /// Appends a countdown tile, materializing the default surface if needed.
    func addCountdown(_ countdownId: UUID, toAlbumId albumId: UUID) {
        appendSurfaceToken(
            ShowCountdownToken.token(for: countdownId),
            toAlbumId: albumId
        )
    }

    /// Drops a countdown tile from this Show's surface.
    func removeCountdown(_ countdownId: UUID, fromAlbumId albumId: UUID) {
        removeSurfaceToken(ShowCountdownToken.token(for: countdownId), fromAlbumId: albumId)
    }

    /// Appends a template card tile, materializing the default surface if needed.
    func addTemplate(_ templateId: UUID, toAlbumId albumId: UUID) {
        appendSurfaceToken(ShowTemplateToken.token(for: templateId), toAlbumId: albumId)
    }

    /// Drops a template card tile from this Show's surface (tombstoned so the
    /// removal syncs to the Mac).
    func removeTemplate(_ templateId: UUID, fromAlbumId albumId: UUID) {
        removeSurfaceToken(ShowTemplateToken.token(for: templateId), fromAlbumId: albumId)
    }

    /// Removes one surface token and records a dated removal marker for sync.
    private func removeSurfaceToken(_ token: String, fromAlbumId albumId: UUID) {
        guard let index = albums.firstIndex(where: { $0.id == albumId }) else { return }
        guard var surface = albums[index].surfaceIds,
              surface.contains(token) else { return }
        surface.removeAll { $0 == token }
        SyncTombstones.markRemoved(token, in: &albums[index].deletedSurfaceIds)
        albums[index].surfaceIds = LocalAlbum.sanitizedSurface(
            surface, itemIds: albums[index].itemIds
        )
        persist(changedAlbumId: albumId)
        scheduleShowSaveIfNeeded(albumId)
    }

    /// Replaces the retired singleton Countdown tool with a real countdown token.
    func replaceLegacyCountdownTool(with countdownId: UUID, albumId: UUID) {
        guard let index = albums.firstIndex(where: { $0.id == albumId }) else { return }
        materializeSurface(at: index)
        var surface = albums[index].surfaceIds ?? []
        let token = ShowCountdownToken.token(for: countdownId)
        surface = surface.map { $0 == ShowCountdownToken.legacyTool ? token : $0 }
        if !surface.contains(token) {
            surface.append(token)
        }
        SyncTombstones.markRemoved(ShowCountdownToken.legacyTool, in: &albums[index].deletedSurfaceIds)
        SyncTombstones.markAdded(token, in: &albums[index].deletedSurfaceIds)
        albums[index].surfaceIds = LocalAlbum.sanitizedSurface(
            surface, itemIds: albums[index].itemIds
        )
        persist(changedAlbumId: albumId)
        scheduleShowSaveIfNeeded(albumId)
    }

    /// Appends a Live Poll card, materializing the default surface if needed.
    func addLivePoll(_ livePollId: UUID, toAlbumId albumId: UUID) {
        appendSurfaceToken(
            ShowLivePollToken.token(for: livePollId),
            toAlbumId: albumId
        )
    }

    /// Drops a Live Poll card from this Show's surface.
    func removeLivePoll(_ livePollId: UUID, fromAlbumId albumId: UUID) {
        guard let index = albums.firstIndex(where: { $0.id == albumId }) else { return }
        let token = ShowLivePollToken.token(for: livePollId)
        guard var surface = albums[index].surfaceIds,
              surface.contains(token) else { return }
        surface.removeAll { $0 == token }
        SyncTombstones.markRemoved(token, in: &albums[index].deletedSurfaceIds)
        albums[index].surfaceIds = LocalAlbum.sanitizedSurface(
            surface, itemIds: albums[index].itemIds
        )
        persist(changedAlbumId: albumId)
        scheduleShowSaveIfNeeded(albumId)
    }

    /// Removes the retired singleton Live Poll tool (no pollId to recover).
    func dropLegacyLivePollTool(albumId: UUID) {
        guard let index = albums.firstIndex(where: { $0.id == albumId }) else { return }
        guard var surface = albums[index].surfaceIds,
              surface.contains(ShowLivePollToken.legacyTool) else { return }
        surface.removeAll { $0 == ShowLivePollToken.legacyTool }
        SyncTombstones.markRemoved(ShowLivePollToken.legacyTool, in: &albums[index].deletedSurfaceIds)
        albums[index].surfaceIds = LocalAlbum.sanitizedSurface(
            surface, itemIds: albums[index].itemIds
        )
        persist(changedAlbumId: albumId)
        scheduleShowSaveIfNeeded(albumId)
    }

    /// Writes `token` onto the Show grid and persists the surface.
    private func appendSurfaceToken(_ token: String, toAlbumId albumId: UUID) {
        guard let index = albums.firstIndex(where: { $0.id == albumId }) else { return }
        materializeSurface(at: index)
        var surface = albums[index].surfaceIds ?? []
        if !surface.contains(token) {
            surface.append(token)
        }
        SyncTombstones.markAdded(token, in: &albums[index].deletedSurfaceIds)
        albums[index].surfaceIds = LocalAlbum.sanitizedSurface(
            surface, itemIds: albums[index].itemIds
        )
        persist(changedAlbumId: albumId)
        scheduleShowSaveIfNeeded(albumId)
    }

    /// Writes the default surface so later hide/show edits persist.
    private func materializeSurface(at index: Int) {
        guard albums[index].surfaceIds == nil else { return }
        let showId = albums[index].id
        let slideshows = SlideshowStore.shared.slideshows(forShowId: showId)
            .map { ShowSlideshowToken.token(for: $0.id) }
        let countdowns = CountdownStore.shared.countdowns(forShowId: showId)
            .map { ShowCountdownToken.token(for: $0.id) }
        let livePolls = LivePollStore.shared.polls(forShowId: showId)
            .map { ShowLivePollToken.token(for: $0.id) }
        let templates = TemplateCardStore.shared.cards(forShowId: showId)
            .map { ShowTemplateToken.token(for: $0.id) }
        albums[index].surfaceIds =
            ShowToolToken.all + albums[index].itemIds
            + slideshows + countdowns + livePolls + templates
    }

    /// Sets the Show's own screen size (nil = standard full screen).
    func setScreenSize(_ size: ShowScreenSize?, albumId: UUID) {
        guard let index = albums.firstIndex(where: { $0.id == albumId }) else { return }
        guard albums[index].screenSize != size else { return }
        albums[index].screenSize = size
        persist(changedAlbumId: albumId)
        scheduleShowSaveIfNeeded(albumId)
    }

    /// Turns card titles on or off for every card in `albumId` (Settings).
    func setCardTitlesShown(_ shown: Bool, albumId: UUID) {
        guard let index = albums.firstIndex(where: { $0.id == albumId }) else { return }
        guard albums[index].cardTitlesShown != shown else { return }
        albums[index].cardTitlesShown = shown
        persist(changedAlbumId: albumId)
        scheduleShowSaveIfNeeded(albumId)
    }

    /// Sets the cover thumbnail for `albumId` when `itemId` is a member.
    func setCover(itemId: String, albumId: UUID) {
        guard let index = albums.firstIndex(where: { $0.id == albumId }) else { return }
        guard albums[index].itemIds.contains(itemId) else { return }
        guard albums[index].coverId != itemId else { return }
        albums[index].coverId = itemId
        persist(changedAlbumId: albumId)
        scheduleShowSaveIfNeeded(albumId)
    }

    /// Drops `itemId` from every album (e.g. after library delete).
    func removeItemFromAllAlbums(itemId: String) {
        var changedIds: [UUID] = []
        for index in albums.indices {
            let before = albums[index].itemIds.count
            albums[index].itemIds.removeAll { $0 == itemId }
            if var surface = albums[index].surfaceIds {
                surface.removeAll { $0 == itemId }
                albums[index].surfaceIds = LocalAlbum.sanitizedSurface(
                    surface, itemIds: albums[index].itemIds
                )
            }
            guard albums[index].itemIds.count != before else { continue }
            changedIds.append(albums[index].id)
            if albums[index].coverId == itemId {
                albums[index].coverId = albums[index].itemIds.first
            }
        }
        guard !changedIds.isEmpty else { return }
        persist()
        for id in changedIds {
            scheduleShowSaveIfNeeded(id)
        }
        if let pageId = UUID(uuidString: itemId) {
            WebPageStore.shared.purgeRetainedIfUnused(id: pageId)
        }
    }

    /// Removes membership ids that are no longer in the library.
    ///
    /// Capture, import, website, and PDF ids are always kept — they are phone-owned
    /// and must not be stripped when an Apple TV manifest omits them.
    func pruneMissingItems(keeping validIds: Set<String>) {
        let captureKeep = CaptureStore.shared.keepIds
        let importKeep = ImportedMediaStore.shared.keepIds
        let webKeep = WebPageStore.shared.keepIds
        let pdfKeep = PDFStore.shared.keepIds
        let keep = validIds
            .union(captureKeep)
            .union(importKeep)
            .union(webKeep)
            .union(pdfKeep)
        var changedIds: [UUID] = []
        for index in albums.indices {
            let before = albums[index].itemIds
            let after = before.filter { keep.contains($0) }
            guard after != before else { continue }
            albums[index].itemIds = after
            if let surface = albums[index].surfaceIds {
                albums[index].surfaceIds = LocalAlbum.sanitizedSurface(
                    surface, itemIds: after
                )
            }
            changedIds.append(albums[index].id)
            if let cover = albums[index].coverId, !after.contains(cover) {
                albums[index].coverId = after.first
            }
        }
        guard !changedIds.isEmpty else { return }
        persist()
        for id in changedIds {
            scheduleShowSaveIfNeeded(id)
        }
    }

    /// Album with `id`, if any.
    /// Adds a Prompter tile to Show `showId` and returns its token and script id.
    ///
    /// Uses the Show's first-Prompter slot when it is free and its kept script (from a
    /// removed tile) is empty or `reuseKeptScript`; otherwise a new extra Prompter
    /// with its own empty script.
    @discardableResult
    func addPrompter(toShowId showId: UUID, reuseKeptScript: Bool = true) -> (token: String, scriptId: UUID)? {
        guard let album = album(id: showId) else { return nil }
        let firstFree = !album.resolvedSurfaceIds.contains(ShowToolToken.prompter)
        let keptScript = PrompterScriptStore.shared.hasScript(forShowId: showId)
        let token = firstFree && (reuseKeptScript || !keptScript)
            ? ShowToolToken.prompter
            : ShowToolToken.newExtraPrompterToken()
        guard let scriptId = ShowToolToken.prompterScriptId(from: token, showId: showId) else { return nil }
        showTool(token, albumId: showId)
        return (token, scriptId)
    }

    func album(id: UUID) -> LocalAlbum? {
        albums.first { $0.id == id }
    }

    /// Inserts or replaces an album from CloudKit without scheduling a local-originated save.
    ///
    /// Callers that own the sync engine should set `isApplyingRemote` around this so the
    /// store's `didChange` observer does not immediately re-upload.
    ///
    /// Joined Shows that share a title with a local Show get a `(2)`-style suffix so
    /// Home never lists two identical names.
    func applySynced(_ album: LocalAlbum, modifiedAt: Date) {
        var incoming = album
        incoming.name = uniquifiedName(album.name, excluding: album.id)
        if let pending = pendingDeletes[incoming.id] {
            incoming.lastOpenedAt = LocalAlbum.latest(pending.album.lastOpenedAt, incoming.lastOpenedAt)
            pendingDeletes[incoming.id] = (incoming, pending.index)
        } else if let index = albums.firstIndex(where: { $0.id == incoming.id }) {
            // When this phone last opened a Show is local: it is not in the iCloud
            // record, so a remote copy arrives without it. Keep ours, or Recents
            // falls back to the creation date ("2 months ago") on a Show just opened.
            incoming.lastOpenedAt = LocalAlbum.latest(
                albums[index].lastOpenedAt,
                incoming.lastOpenedAt
            )
            albums[index] = incoming
        } else {
            albums.insert(incoming, at: 0)
        }
        // Persist LWW clock so bootstrap/enqueue don't invent a newer local stamp.
        if modifiedAt > .distantPast {
            UserDefaults.standard.set(
                modifiedAt.timeIntervalSince1970,
                forKey: CloudKitSchema.showModifiedKey(for: incoming.id)
            )
        }
        persist(changedAlbumId: incoming.id)
    }

    // MARK: - Delete with Undo

    /// Hides a Show for a delete that waits on Undo. Nothing is synced or removed:
    /// it stays saved (and in iCloud) until `commitPendingDelete`.
    /// - Returns: false when there is no such Show.
    @discardableResult
    func beginPendingDelete(id: UUID) -> Bool {
        guard let index = albums.firstIndex(where: { $0.id == id }) else { return false }
        pendingDeletes[id] = (albums.remove(at: index), index)
        persist(changedAlbumId: id, visibilityOnly: true)
        return true
    }

    /// Undo: shows the Show again where it was. A Show created meanwhile under the
    /// same name keeps it; this one is renamed `Name (2)` and synced.
    /// - Returns: false when it is no longer waiting (already deleted).
    @discardableResult
    func cancelPendingDelete(id: UUID) -> Bool {
        guard restorePendingDeleteSilently(id: id),
              let index = albums.firstIndex(where: { $0.id == id }) else { return false }
        let name = uniquifiedName(albums[index].name, excluding: id)
        guard name != albums[index].name else {
            persist(changedAlbumId: id, visibilityOnly: true)
            return true
        }
        albums[index].name = name
        persist(changedAlbumId: id)
        scheduleShowSaveIfNeeded(id)
        return true
    }

    /// Deletes a hidden Show for real (iCloud, slideshows, countdowns, polls, scripts).
    func commitPendingDelete(id: UUID) {
        guard pendingDeletes[id] != nil else { return }
        delete(id: id)
    }

    /// Whether `id` is hidden for a delete that waits on Undo.
    func isPendingDelete(id: UUID) -> Bool {
        pendingDeletes[id] != nil
    }

    /// The Show with `id` even while hidden for a pending delete — for sync, which
    /// must keep saving and merging it until the delete really happens.
    func albumIncludingPendingDelete(id: UUID) -> LocalAlbum? {
        album(id: id) ?? pendingDeletes[id]?.album
    }

    /// Every Show as saved on disk: hidden ones back in their places.
    private var albumsIncludingPendingDeletes: [LocalAlbum] {
        var all = albums
        for pending in pendingDeletes.values.sorted(by: { $0.index < $1.index }) {
            all.insert(pending.album, at: min(pending.index, all.count))
        }
        return all
    }

    /// Moves a hidden Show back into `albums` without saving or notifying.
    @discardableResult
    private func restorePendingDeleteSilently(id: UUID) -> Bool {
        guard let pending = pendingDeletes.removeValue(forKey: id) else { return false }
        albums.insert(pending.album, at: min(pending.index, albums.count))
        return true
    }

    private func scheduleShowSaveIfNeeded(_ id: UUID) {
        guard !EclipseSyncController.shared.isApplyingRemote else { return }
        EclipseSyncController.shared.backend.scheduleShowSave(id: id)
    }

    // MARK: - Persistence

    private func load() {
        albums = SalvagingListDecoder.decodeList(
            LocalAlbum.self,
            forKey: itemsKey,
            from: defaults,
            logger: logger
        ).elements
    }

    /// - Parameter changedAlbumId: When known, lets observers scope work to one Show
    ///   instead of re-uploading every album on any mutation.
    private func persist(changedAlbumId: UUID? = nil, visibilityOnly: Bool = false) {
        do {
            let data = try JSONEncoder().encode(albumsIncludingPendingDeletes)
            defaults.set(data, forKey: itemsKey)
            var info: [AnyHashable: Any]?
            if let changedAlbumId {
                info = [Self.changedAlbumIdKey: changedAlbumId]
            }
            if visibilityOnly {
                info = (info ?? [:]).merging([Self.visibilityOnlyKey: true]) { $1 }
            }
            NotificationCenter.default.post(
                name: Self.didChangeNotification,
                object: self,
                userInfo: info
            )
        } catch {
            logger.error("Failed to encode local albums: \(error.localizedDescription)")
        }
    }
}
