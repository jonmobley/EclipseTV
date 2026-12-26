//
//  TVLibraryStore.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

// TVLibraryStore.swift
import UIKit
import AVFoundation
import os.log

/// Receives updates as the companion's read-only mirror of the Apple TV library.
protocol TVLibraryStoreDelegate: AnyObject {
    func libraryStoreDidUpdateItems(_ store: TVLibraryStore)
    func libraryStoreDidUpdateCurrent(_ store: TVLibraryStore)
    func libraryStore(_ store: TVLibraryStore, didUpdateThumbnailFor id: String)
    func libraryStoreDidChangeConnection(_ store: TVLibraryStore)
    /// The live video's playback state (play/pause/position/duration) changed.
    func libraryStoreDidUpdatePlayback(_ store: TVLibraryStore)
}

/// Live playback state mirrored from the Apple TV for the currently playing video.
struct PlaybackState: Equatable {
    var itemId: String?
    var isPlaying: Bool = false
    var currentTime: Double = 0
    var duration: Double = 0
}

/// Read-only mirror of the Apple TV library, populated from Multipeer messages and
/// cached on disk. State is namespaced per Apple TV **and** per Landscape / Vertical
/// library mode. Legacy unscoped keys migrate to landscape.
@MainActor
final class TVLibraryStore {

    /// Shared instance written by `iPhoneConnectionManager` and read by the grid.
    static let shared = TVLibraryStore()

    /// Posted when a library thumbnail is written or rebuilt (`userInfo[thumbnailIdKey]`).
    static let thumbnailDidChangeNotification =
        Notification.Name("TVLibraryStore.thumbnailDidChange")
    /// `userInfo` key for the media id whose thumbnail changed.
    static let thumbnailIdKey = "id"
    /// `userInfo` key for the new picture, when there is one (absent when loading gave
    /// up). Carried so a screen can paint it without reading the purgeable cache back.
    static let thumbnailImageKey = "image"

    // MARK: - State

    private(set) var items: [LibraryItemDTO] = [] {
        // Any write (append, remove, element replace, whole-array swap) drops the index.
        didSet {
            itemIndexById = nil
            prepareCrossfadeLoops()
        }
    }
    private(set) var currentId: String?

    /// Ids the Apple TV listed in its latest manifest for the active mode. Their
    /// availability is the TV's to say; the iCloud merge never turns it off.
    /// Saved per TV and mode beside the cached list, so a Display Mode switch or a
    /// relaunch still knows which cached rows were the TV's.
    private var tvManifestIds: Set<String> = []

    /// Position of each id in `items`, built on first `item(id:)` after a change.
    /// The Show grid resolves every tile by id several times per tile while
    /// scrolling; a linear `items.first(where:)` there made big Shows hitch.
    private var itemIndexById: [String: Int]?

    /// Active Landscape / Vertical bucket (tracks `ExternalOutputSettings.libraryMode`).
    private(set) var activeLibraryMode: EclipseShareProtocol.LibraryMode = .landscape

    /// The Apple TV whose library is currently being shown, or nil if none has ever
    /// been selected. Used to namespace all persisted state.
    private(set) var activeTVName: String?

    /// Whether we are currently connected to the Apple TV. Not persisted.
    private(set) var isOnline = false

    /// Live playback state for the currently playing video on the Apple TV. Not persisted.
    private(set) var playback = PlaybackState()

    /// Decoded grid thumbnails: purgeable `NSCache` + on-screen pins (see cache type).
    private let thumbnails = ThumbnailMemoryCache(
        megabyteLimit: ThumbnailMemoryCache.defaultMegabyteLimit()
    )

    /// Ids with a disk load already in flight, so a scrolling grid doesn't kick off
    /// duplicate reads for the same cell.
    private var pendingDiskLoads: Set<String> = []
    /// Miss retries while LocalMedia / JPEG writes are still landing.
    private var diskLoadAttempts: [String: Int] = [:]
    /// Ids whose picture could not be built after every retry (no file on this phone,
    /// or an unreadable one). Asking again on every tile redraw restarted the whole
    /// retry cycle, video decoding included, and held up the tiles that could load.
    /// Cleared when something that could change the answer happens: a file lands, a
    /// picture is handed in, or the library / Display Mode switches.
    private var failedDiskLoads: Set<String> = []

    /// Serial queue for thumbnail writes and pruning (order matters there).
    private let ioQueue = DispatchQueue(label: "com.eclipseapp.ios.TVLibraryStore.io", qos: .utility)

    /// Thumbnail reads, several at once. Reads used to share the serial `ioQueue`, so
    /// one slow file held every tile behind it (5–10 s waits on a fresh import).
    private let decodeQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "com.eclipseapp.ios.TVLibraryStore.decode"
        queue.maxConcurrentOperationCount = 4
        queue.qualityOfService = .userInitiated
        return queue
    }()

    /// Video poster frames decode video, so only two run at a time; photos never wait on them.
    private let posterLimiter = AsyncLimiter(limit: 2)

    weak var delegate: TVLibraryStoreDelegate?

    var isEmpty: Bool { items.isEmpty }

    // MARK: - Persistence Config

    private let itemsKeyPrefix = "EclipseTV.companion.items."
    private let currentIdKeyPrefix = "EclipseTV.companion.currentId."
    private let tvIdsKeyPrefix = "EclipseTV.companion.tvIds."
    private let activeTVNameKey = "EclipseTV.companion.activeTVName"

    private let baseThumbnailDirectory: URL
    private let logger = Logger(subsystem: "com.eclipseapp.ios", category: "TVLibraryStore")
    private var settingsObserver: NSObjectProtocol?

    private init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        baseThumbnailDirectory = caches.appendingPathComponent("TVLibraryThumbnails", isDirectory: true)
        try? FileManager.default.createDirectory(at: baseThumbnailDirectory, withIntermediateDirectories: true)

        activeLibraryMode = ExternalOutputSettings.libraryMode

        if let name = UserDefaults.standard.string(forKey: activeTVNameKey) {
            activeTVName = name
            migrateLegacyKeysIfNeeded(for: name)
            ensureThumbnailDirectory()
            loadPersistedManifest()
        }
        runLaunchRecovery()
        // Live selection is session-scoped. Restoring a previous `currentId` made
        // Show tiles look live on launch even when nothing was selected this session.
        clearCurrentIdForColdLaunch()

        // Files can land while the app is away (iCloud, a restore), so give tiles that
        // had nothing to draw another go when it comes back.
        NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.failedDiskLoads.removeAll() }
        }

        settingsObserver = NotificationCenter.default.addObserver(
            forName: ExternalOutputSettings.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.syncLibraryModeFromSettings()
            }
        }
    }

    deinit {
        if let settingsObserver {
            NotificationCenter.default.removeObserver(settingsObserver)
        }
    }

    // MARK: - Mode Switching

    /// Reloads the in-memory bucket when Display Mode changes.
    func syncLibraryModeFromSettings() {
        let mode = ExternalOutputSettings.libraryMode
        guard mode != activeLibraryMode else { return }
        persistManifest()
        activeLibraryMode = mode
        thumbnails.removeAll()
        pendingDiskLoads.removeAll()
        diskLoadAttempts.removeAll()
        failedDiskLoads.removeAll()
        ensureThumbnailDirectory()
        loadPersistedManifest()
        mergePendingUploads()
        mergeCaptures()
        mergeImportedMedia()
        recoverOrphanedLocalMedia()
        warmMissingThumbnails()
        fillMissingVideoDurations()
        playback = PlaybackState()
        delegate?.libraryStoreDidUpdateItems(self)
        delegate?.libraryStoreDidUpdateCurrent(self)
        delegate?.libraryStoreDidUpdatePlayback(self)
        logger.info("Library mode -> \(mode.rawValue, privacy: .public)")
    }

    // MARK: - Active TV Selection

    /// Switches the active library to `name`, loading that TV's persisted manifest.
    func setActiveTV(_ name: String) {
        KnownTVRegistry.shared.remember(name: name)

        guard name != activeTVName else { return }
        activeTVName = name
        UserDefaults.standard.set(name, forKey: activeTVNameKey)

        migrateLegacyKeysIfNeeded(for: name)
        thumbnails.removeAll()
        pendingDiskLoads.removeAll()
        diskLoadAttempts.removeAll()
        failedDiskLoads.removeAll()
        ensureThumbnailDirectory()
        loadPersistedManifest()
        mergePendingUploads()
        mergeCaptures()
        mergeImportedMedia()
        recoverOrphanedLocalMedia()
        warmMissingThumbnails()
        fillMissingVideoDurations()

        delegate?.libraryStoreDidUpdateItems(self)
        delegate?.libraryStoreDidUpdateCurrent(self)
    }

    // MARK: - Reads

    /// The library item with this id, same as `items.first { $0.id == id }` but O(1).
    func item(id: String) -> LibraryItemDTO? {
        let index: [String: Int]
        if let built = itemIndexById {
            index = built
        } else {
            var built = [String: Int](minimumCapacity: items.count)
            // Keep the first match on a duplicate id, as `first(where:)` did.
            for (offset, item) in items.enumerated() where built[item.id] == nil {
                built[item.id] = offset
            }
            itemIndexById = built
            index = built
        }
        guard let offset = index[id], items.indices.contains(offset) else { return nil }
        return items[offset]
    }

    /// Whether the library has an item with this id.
    func containsItem(id: String) -> Bool {
        item(id: id) != nil
    }

    func thumbnail(for id: String) -> UIImage? {
        if let cached = thumbnails[id] { return cached }
        loadThumbnailFromDisk(id)
        return nil
    }

    /// Pins thumbnails for tiles currently on screen (and the live item for the hero).
    ///
    /// Call after layout / reload so go-live memory pressure can’t blank visible cells
    /// when `NSCache` purges. Off-screen tiles reload from disk when they scroll in.
    func setVisibleThumbnailIds(_ ids: Set<String>) {
        thumbnails.setVisibleIds(ids)
    }

    /// Pins one on-screen thumb without walking the rest of the grid.
    func pinVisibleThumbnailId(_ id: String) {
        thumbnails.pinVisibleId(id)
    }

    /// Loads a cached thumb, or rebuilds one from LocalMedia / the other mode's cache.
    ///
    /// Cached JPEGs and photos decode on `decodeQueue`; a video with no usable cached
    /// thumb gets its poster built separately (`posterLimiter`), so it never holds up
    /// the tiles around it.
    private func loadThumbnailFromDisk(_ id: String) {
        guard !pendingDiskLoads.contains(id), !failedDiskLoads.contains(id) else { return }
        pendingDiskLoads.insert(id)
        let tvName = activeTVName
        let mode = activeLibraryMode
        let thumbURLs = thumbnailCandidateURLs(for: id)
        let mediaURLs = [
            LocalMediaStore.shared.localURL(forId: id, mode: mode),
            LocalMediaStore.shared.localURL(
                forId: id,
                mode: mode == .landscape ? .vertical : .landscape
            )
        ].compactMap { $0 }
        let isVideo = item(id: id)?.isVideo ?? Self.isVideoFilename(id)
        let signposter = PerformanceSignposts.signposter
        let signpostID = signposter.makeSignpostID()
        let interval = signposter.beginInterval("Thumbnail", id: signpostID)

        decodeQueue.addOperation {
            var image: UIImage?
            // Only a thumb rebuilt from another location needs writing back; the active
            // mode's own cache file would otherwise be re-encoded on every single load.
            var needsPersist = true

            // A dark saved poster: kept in hand in case nothing brighter can be made.
            var darkSaved: (image: UIImage, isFirst: Bool)?
            for url in thumbURLs {
                if let loaded = ThumbnailDecoder.decode(fileURL: url) {
                    // A dark poster is right when it was chosen by hand or is the
                    // brightest frame the video has (`.keep` marker beside it).
                    // Otherwise it is an encoder's black first frame: try again.
                    if isVideo && !VideoPosterFrame.isUsable(loaded)
                        && !Self.isMarkedFinal(url) {
                        if darkSaved == nil { darkSaved = (loaded, url == thumbURLs.first) }
                        continue
                    }
                    image = loaded
                    needsPersist = url != thumbURLs.first
                    break
                }
            }
            if image == nil, !isVideo {
                for url in mediaURLs {
                    image = ThumbnailDecoder.decode(fileURL: url)
                    if image != nil { break }
                }
            }
            let decoded = image
            let persist = needsPersist
            let dark = darkSaved

            Task { @MainActor in
                if decoded == nil, isVideo, !mediaURLs.isEmpty {
                    let found = await self.posterLimiter.run {
                        await Self.firstPoster(from: mediaURLs)
                    }
                    // Only a search through the whole video settles that a dark
                    // poster is its best; otherwise it is tried again later.
                    self.finishThumbnailLoad(
                        id: id, image: found?.image ?? dark?.image, needsPersist: true,
                        isFinal: found?.isComplete ?? false, tvName: tvName, mode: mode
                    )
                } else if decoded == nil, let dark {
                    // No video file on this phone: a dark poster beats an empty tile.
                    self.finishThumbnailLoad(
                        id: id, image: dark.image, needsPersist: !dark.isFirst,
                        tvName: tvName, mode: mode
                    )
                } else {
                    self.finishThumbnailLoad(
                        id: id, image: decoded, needsPersist: persist,
                        tvName: tvName, mode: mode
                    )
                }
                signposter.endInterval("Thumbnail", interval)
            }
        }
    }

    /// First usable poster among `urls` (active mode's file, then the other mode's).
    private nonisolated static func firstPoster(
        from urls: [URL]
    ) async -> VideoPosterFrame.Result? {
        for url in urls {
            if let found = await VideoPosterFrame.search(at: url) { return found }
        }
        return nil
    }

    /// Main-actor tail of a thumbnail load: cache, persist, notify, or retry on a miss.
    private func finishThumbnailLoad(
        id: String,
        image: UIImage?,
        needsPersist: Bool,
        isFinal: Bool = false,
        tvName: String?,
        mode: EclipseShareProtocol.LibraryMode
    ) {
        pendingDiskLoads.remove(id)
        guard activeTVName == tvName, activeLibraryMode == mode else { return }
        // Miss / failure: leave pending clear so the next configure can retry.
        guard let image else {
            scheduleThumbnailRetry(id: id, tvName: tvName, mode: mode)
            return
        }
        diskLoadAttempts.removeValue(forKey: id)
        // Always re-insert — refills NSCache after a memory-pressure purge.
        thumbnails[id] = image
        if needsPersist {
            persistThumbnail(image, forId: id, isFinal: isFinal)
        }
        notifyThumbnailUpdated(for: id, image: image)
    }

    /// True once every retry for `id` has failed: there is nothing on this phone to
    /// draw it from, so its tile can say so instead of looking like it is loading.
    func thumbnailLoadFailed(for id: String) -> Bool {
        failedDiskLoads.contains(id)
    }

    /// Whether the Apple TV's own list includes `id` (its file may live only there).
    func isListedByAppleTV(_ id: String) -> Bool {
        tvManifestIds.contains(id)
    }

    /// Marker beside a saved poster: use it as it is, even when it is dark.
    private nonisolated static func finalMarkerURL(for thumbnailURL: URL) -> URL {
        // Was `.final`, which older builds also wrote after a search that had only
        // managed to read a black first frame; those are looked at again.
        thumbnailURL.deletingPathExtension().appendingPathExtension("keep")
    }

    private nonisolated static func isMarkedFinal(_ thumbnailURL: URL) -> Bool {
        FileManager.default.fileExists(atPath: finalMarkerURL(for: thumbnailURL).path)
    }

    /// Thumbnail paths: active mode, other mode, then legacy flat `<tvHash>/<idHash>.jpg`.
    private func thumbnailCandidateURLs(for id: String) -> [URL] {
        guard let name = activeTVName else { return [] }
        let tvDir = baseThumbnailDirectory
            .appendingPathComponent(Self.stableHash(name), isDirectory: true)
        let file = "\(Self.stableHash(id)).jpg"
        let other: EclipseShareProtocol.LibraryMode =
            activeLibraryMode == .landscape ? .vertical : .landscape
        return [
            tvDir.appendingPathComponent(activeLibraryMode.directoryName)
                .appendingPathComponent(file),
            tvDir.appendingPathComponent(other.directoryName).appendingPathComponent(file),
            tvDir.appendingPathComponent(file)
        ]
    }

    func item(at index: Int) -> LibraryItemDTO? {
        guard index >= 0 && index < items.count else { return nil }
        return items[index]
    }

    // MARK: - Connection State

    func setOnline(_ online: Bool) {
        guard online != isOnline else { return }
        isOnline = online
        if !online, playback != PlaybackState() {
            playback = PlaybackState()
            delegate?.libraryStoreDidUpdatePlayback(self)
        }
        delegate?.libraryStoreDidChangeConnection(self)
    }

    // MARK: - Updates (from the connection manager)

    /// Replaces the full manifest for `mode`. When `mode` matches the active bucket,
    /// updates the UI; otherwise persists quietly into that mode's cache.
    func updateManifest(items: [LibraryItemDTO],
                        currentId: String?,
                        mode: EclipseShareProtocol.LibraryMode = ExternalOutputSettings.libraryMode) {
        let modeSuffix = mode.rawValue
        let manifestIds = Set(items.map { $0.id })

        for id in PendingUploadStore.shared.pendingIds(for: mode) where manifestIds.contains(id) {
            PendingUploadStore.shared.remove(id: id, mode: mode)
        }

        // An empty remote bucket must not wipe phone-side LocalMedia (e.g. TV Caches
        // miss after Landscape/Vertical migration). Recover local files instead.
        if items.isEmpty {
            let localIds = LocalMediaStore.shared.storedIds(for: mode)
            if !localIds.isEmpty {
                logger.warning(
                    "Ignoring empty \(modeSuffix, privacy: .public) manifest; \(localIds.count) local files remain"
                )
                if mode == activeLibraryMode {
                    mergePendingUploads()
                    recoverOrphanedLocalMedia()
                    persistManifest()
                    delegate?.libraryStoreDidUpdateItems(self)
                }
                return
            }
        }

        PendingTVDeleteStore.shared.reconcile(manifestIds: manifestIds, mode: mode)
        persistTVManifestIds(manifestIds, mode: mode)
        if mode != activeLibraryMode {
            persistBucket(items: items, currentId: currentId, mode: mode)
            logger.debug("Stored offline manifest for mode \(modeSuffix, privacy: .public)")
            return
        }

        self.items = items
        self.currentId = currentId
        tvManifestIds = manifestIds
        mergePendingUploads()
        mergeCaptures()
        mergeImportedMedia()
        recoverOrphanedLocalMedia()
        dropItemsWaitingForTVDelete()

        let keepIds = Set(self.items.map { $0.id })
            .union(PendingUploadStore.shared.pendingIds(for: mode))
            .union(CaptureStore.shared.keepIds)
            .union(ImportedMediaStore.shared.keepIds)
        thumbnails.retain(ids: keepIds)
        pruneDiskThumbnails(keeping: keepIds)
        // Keep full-res copies that still exist on disk even if the TV omitted them.
        // Captures are never pruned by TV manifests (separate root in LocalMediaStore).
        // Slideshows and Show membership use the same set so a TV omit cannot
        // empty a just-created slideshow whose files are still local-only.
        let localKeep = keepIds.union(Set(LocalMediaStore.shared.storedIds(for: mode)))
        LocalMediaStore.shared.prune(keeping: localKeep, mode: mode)
        LocalAlbumStore.shared.pruneMissingItems(keeping: localKeep)
        SlideshowStore.shared.pruneMissingItems(keeping: localKeep)
        persistManifest()
        fillMissingVideoDurations()

        delegate?.libraryStoreDidUpdateItems(self)
    }

    // MARK: - Local (offline) Additions

    /// Records an item added on the phone for the active library mode.
    /// - Parameter showId: Show that owns this import for CloudKit, if any.
    func addLocalItem(
        _ item: LibraryItemDTO,
        thumbnail: UIImage?,
        showId: UUID? = nil
    ) {
        let mode = activeLibraryMode
        PendingUploadStore.shared.enqueue(item, mode: mode)
        // Offline / never-paired: mint "My Library" so thumbnails have a disk home
        // before the first persist (otherwise batch imports only keep the last few
        // in NSCache and Slideshow rows stay blank).
        ensureLibraryIdentity()
        ensureThumbnailDirectory()
        failedDiskLoads.remove(item.id)
        if let thumbnail = thumbnail {
            let thumb = ThumbnailDecoder.downsample(thumbnail)
            thumbnails[item.id] = thumb
            persistThumbnail(thumb, forId: item.id)
            notifyThumbnailUpdated(for: item.id, image: thumb)
        }
        if !items.contains(where: { $0.id == item.id }) {
            items.append(item)
            persistManifest()
        }
        if !CaptureStore.shared.contains(id: item.id) {
            _ = ImportedMediaStore.shared.register(
                libraryId: item.id,
                isVideo: item.isVideo,
                duration: item.duration,
                orientation: ExternalOutputSettings.orientation,
                showId: showId
            )
        }
        delegate?.libraryStoreDidUpdateItems(self)
    }

    /// Removes a not-yet-synced local item from the active mode.
    func removeLocalItem(id: String) {
        let mode = activeLibraryMode
        PendingUploadStore.shared.remove(id: id, mode: mode)
        LocalMediaStore.shared.remove(id: id, mode: mode)
        thumbnails[id] = nil
        if let index = items.firstIndex(where: { $0.id == id }) {
            items.remove(at: index)
            persistManifest()
        }
        if currentId == id { currentId = nil }
        LocalAlbumStore.shared.removeItemFromAllAlbums(itemId: id)
        SlideshowStore.shared.removeItemFromAllSlideshows(itemId: id)
        if let imported = ImportedMediaStore.shared.record(id: id) {
            ImportedMediaStore.shared.markDeleted(cloudId: imported.cloudId)
        }
        delegate?.libraryStoreDidUpdateItems(self)
    }

    /// Deletes an Apple TV item from this phone while no EclipseTV is linked, and
    /// remembers to delete the TV's copy once it is (`PendingTVDeleteStore`).
    func removeItemUntilTVLinks(id: String) {
        PendingTVDeleteStore.shared.add(id, mode: activeLibraryMode)
        removeLocalItem(id: id)
    }

    /// Keeps items deleted while unlinked out of the list until the TV drops them.
    private func dropItemsWaitingForTVDelete() {
        let waiting = PendingTVDeleteStore.shared
        items.removeAll { waiting.contains($0.id) }
    }

    /// Appends queued uploads for the active mode that aren't already present.
    private func mergePendingUploads() {
        let existing = Set(items.map { $0.id })
        for item in PendingUploadStore.shared.items(for: activeLibraryMode)
        where !existing.contains(item.id) {
            items.append(item)
        }
    }

    /// Merges phone-owned captures into the display list (never sent to Apple TV).
    @discardableResult
    private func mergeCaptures() -> Bool {
        let mode = ExternalOutputSettings.orientation
        let dtos = CaptureStore.shared.capturesForCurrentMode
            .filter { $0.orientation == mode }
            .map(\.asLibraryItem)
        return mergeCloudItems(dtos)
    }

    /// Merges CloudKit-synced imports that are not yet in the TV manifest.
    @discardableResult
    private func mergeImportedMedia() -> Bool {
        let mode = ExternalOutputSettings.orientation
        let dtos = ImportedMediaStore.shared.allActive
            .filter { $0.orientation == mode }
            .map(\.asLibraryItem)
        return mergeCloudItems(dtos)
    }

    /// Adds iCloud rows the list doesn't have and keeps existing rows' `isAvailable`
    /// in step with whether this phone has the file. Returns whether anything changed.
    ///
    /// Rows merged while their file was still in iCloud kept `isAvailable == false`
    /// after the download finished, so the tile said "Downloading…" forever and a tap
    /// never played it; and a removed download must go back to "In iCloud". Rows the
    /// Apple TV listed are only ever turned on, never off: the TV playing a file says
    /// nothing about whether this phone has a copy.
    private func mergeCloudItems(_ dtos: [LibraryItemDTO]) -> Bool {
        var indexById: [String: Int] = [:]
        for (index, item) in items.enumerated() where indexById[item.id] == nil {
            indexById[item.id] = index
        }
        var changed = false
        for dto in dtos {
            if let index = indexById[dto.id] {
                let current = items[index].isAvailable
                let gainsFile = current == false && dto.isAvailable != false
                let losesFile = current != false && dto.isAvailable == false
                    && !tvManifestIds.contains(dto.id)
                if gainsFile { failedDiskLoads.remove(dto.id) }
                if gainsFile || losesFile {
                    items[index].isAvailable = dto.isAvailable
                    changed = true
                }
            } else {
                indexById[dto.id] = items.count
                items.append(dto)
                changed = true
            }
        }
        return changed
    }

    /// Re-merges captures after CloudKit fetch / local capture changes.
    func refreshMergedCaptures() {
        guard mergeCaptures() else { return }
        persistManifest()
        delegate?.libraryStoreDidUpdateItems(self)
    }

    /// Re-merges imported CloudKit media after a remote apply or a download.
    func refreshMergedImports() {
        guard mergeImportedMedia() else { return }
        persistManifest()
        delegate?.libraryStoreDidUpdateItems(self)
    }

    /// True when the other Display Mode still has library content.
    func inactiveModeHasContent() -> Bool {
        let other: EclipseShareProtocol.LibraryMode =
            activeLibraryMode == .landscape ? .vertical : .landscape
        if !LocalMediaStore.shared.storedIds(for: other).isEmpty { return true }
        return !persistedItems(for: other).isEmpty
    }

    /// Restores items from LocalMedia / cached manifests.
    private func runLaunchRecovery() {
        ensureLibraryIdentity()
        mergePendingUploads()
        mergeCaptures()
        mergeImportedMedia()
        recoverOrphanedLocalMedia()
        recoverFromCachedManifests()
        dropItemsWaitingForTVDelete()
        warmMissingThumbnails()
        fillMissingVideoDurations()
    }

    /// Drops any persisted live item so launch starts with nothing selected.
    /// A connected Apple TV can reassert live via `current_changed` / manifest.
    private func clearCurrentIdForColdLaunch() {
        currentId = nil
        guard let name = activeTVName else { return }
        let hash = Self.stableHash(name)
        for mode in EclipseShareProtocol.LibraryMode.allCases {
            UserDefaults.standard.removeObject(
                forKey: currentIdKeyPrefix + hash + "." + mode.rawValue
            )
        }
        UserDefaults.standard.removeObject(forKey: currentIdKeyPrefix + hash)
    }

    /// Kicks off disk / LocalMedia thumbnail rebuilds for items missing a preview.
    private func warmMissingThumbnails() {
        for item in items where thumbnails[item.id] == nil {
            loadThumbnailFromDisk(item.id)
        }
    }

    /// Reloads a preview when the full file or JPEG lands after the first miss.
    func retryThumbnailIfMissing(for id: String) {
        failedDiskLoads.remove(id)
        guard thumbnails[id] == nil else { return }
        loadThumbnailFromDisk(id)
    }

    /// Retries a miss while LocalMedia / cache JPEGs are still being written.
    private func scheduleThumbnailRetry(
        id: String,
        tvName: String?,
        mode: EclipseShareProtocol.LibraryMode
    ) {
        let attempt = (diskLoadAttempts[id] ?? 0) + 1
        guard attempt <= 3 else {
            diskLoadAttempts.removeValue(forKey: id)
            failedDiskLoads.insert(id)
            // Lets the tile swap "loading" for "nothing to show".
            notifyThumbnailUpdated(for: id, image: nil)
            return
        }
        diskLoadAttempts[id] = attempt
        let delay = Self.thumbnailRetryDelay(attempt: attempt)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self,
                  self.activeTVName == tvName,
                  self.activeLibraryMode == mode else { return }
            self.loadThumbnailFromDisk(id)
        }
    }

    /// Seconds before retry `attempt` (1...3): 0.35, 0.7, then 2.0.
    ///
    /// The last wait is long enough for a large video still being copied into the
    /// library; the old 1.05 s gave up on those and left the tile blank.
    nonisolated static func thumbnailRetryDelay(attempt: Int) -> TimeInterval {
        attempt >= 3 ? 2.0 : 0.35 * Double(max(attempt, 1))
    }

    private static let localLibraryName = "My Library"

    private func ensureLibraryIdentity() {
        guard activeTVName == nil else { return }
        let hasLocal =
            !LocalMediaStore.shared.storedIds(for: .landscape).isEmpty
            || !LocalMediaStore.shared.storedIds(for: .vertical).isEmpty
            || !PendingUploadStore.shared.allUploads.isEmpty
        guard hasLocal else { return }
        activeTVName = Self.localLibraryName
        UserDefaults.standard.set(Self.localLibraryName, forKey: activeTVNameKey)
        ensureThumbnailDirectory()
    }

    private func recoverOrphanedLocalMedia() {
        // Drop hyphenated / underscore twins created by older orphan matching first.
        dedupeItemsSharingLocalFile()

        let mode = activeLibraryMode
        // Compare against sanitized filenames — disk ids never keep UUID hyphens.
        let existingCanonical = Set(
            items.map { LocalMediaStore.canonicalFileName(forId: $0.id) }
        )
        // Imported only — captures must never enter PendingUpload / Multipeer.
        let orphans = LocalMediaStore.shared.storedIds(for: mode, provenance: .imported)
            .filter { !existingCanonical.contains($0) }
            .filter { !CaptureStore.shared.contains(id: $0) }
        guard !orphans.isEmpty else { return }

        logger.info(
            "Recovering \(orphans.count) local \(mode.rawValue, privacy: .public) items"
        )
        for id in orphans {
            let isVideo = Self.isVideoFilename(id)
            let item = LibraryItemDTO(
                id: id,
                name: id,
                isVideo: isVideo,
                duration: 0,
                isLooping: isVideo ? false : nil,
                isMuted: isVideo ? false : nil,
                isAvailable: true
            )
            PendingUploadStore.shared.enqueue(item, mode: mode)
            if !items.contains(where: { $0.id == id }) {
                items.append(item)
            }
            if let url = LocalMediaStore.shared.localURL(forId: id, mode: mode),
               !isVideo,
               let image = ThumbnailDecoder.decode(fileURL: url) {
                thumbnails[id] = image
                persistThumbnail(image, forId: id)
            }
        }
        persistManifest()
    }

    /// Removes duplicate library rows that point at the same on-disk LocalMedia file.
    ///
    /// Older builds listed UUID ids with hyphens while disk used underscores; orphan
    /// recovery then re-added the disk name as a second item.
    private func dedupeItemsSharingLocalFile() {
        let mode = activeLibraryMode
        var seenCanonical = Set<String>()
        var kept: [LibraryItemDTO] = []
        var removedIds: [String] = []

        for item in items {
            let canonical = LocalMediaStore.canonicalFileName(forId: item.id)
            if seenCanonical.contains(canonical) {
                removedIds.append(item.id)
                continue
            }
            seenCanonical.insert(canonical)
            kept.append(item)
        }

        guard !removedIds.isEmpty else { return }
        logger.info(
            "Removed \(removedIds.count) duplicate \(mode.rawValue, privacy: .public) library rows"
        )
        for id in removedIds {
            PendingUploadStore.shared.remove(id: id, mode: mode)
            thumbnails[id] = nil
            if currentId == id {
                currentId = kept.first(where: {
                    LocalMediaStore.canonicalFileName(forId: $0.id)
                        == LocalMediaStore.canonicalFileName(forId: id)
                })?.id
            }
        }
        items = kept
        persistManifest()
    }

    private func recoverFromCachedManifests() {
        guard items.isEmpty else { return }

        var names = KnownTVRegistry.shared.all().map(\.name)
        if let activeTVName, !names.contains(activeTVName) {
            names.insert(activeTVName, at: 0)
        }
        if !names.contains(Self.localLibraryName) {
            names.append(Self.localLibraryName)
        }

        let mode = activeLibraryMode
        var best: (name: String, items: [LibraryItemDTO], currentId: String?)?
        for name in names {
            migrateLegacyKeysIfNeeded(for: name)
            let decoded = persistedItems(for: mode, tvName: name)
            guard decoded.count > (best?.items.count ?? 0) else { continue }
            let current = UserDefaults.standard.string(
                forKey: currentIdKeyPrefix + Self.stableHash(name) + "." + mode.rawValue
            )
            best = (name, decoded, current)
        }
        guard let best else { return }

        logger.info(
            "Restored \(best.items.count) \(mode.rawValue, privacy: .public) items from \(best.name, privacy: .public)"
        )
        if activeTVName != best.name {
            activeTVName = best.name
            UserDefaults.standard.set(best.name, forKey: activeTVNameKey)
            ensureThumbnailDirectory()
        }
        items = best.items
        currentId = best.currentId
        loadTVManifestIds()
        mergePendingUploads()
        recoverOrphanedLocalMedia()
        persistManifest()
    }

    private func persistedItems(
        for mode: EclipseShareProtocol.LibraryMode,
        tvName: String? = nil
    ) -> [LibraryItemDTO] {
        guard let name = tvName ?? activeTVName else { return [] }
        let key = itemsKeyPrefix + Self.stableHash(name) + "." + mode.rawValue
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([LibraryItemDTO].self, from: data) else {
            return []
        }
        return decoded
    }

    private static func isVideoFilename(_ name: String) -> Bool {
        let ext = (name as NSString).pathExtension.lowercased()
        return ["mp4", "mov", "m4v", "avi", "mkv"].contains(ext)
    }

    func updateCurrentId(_ currentId: String?,
                         mode: EclipseShareProtocol.LibraryMode = ExternalOutputSettings.libraryMode) {
        if mode != activeLibraryMode {
            if let key = currentIdKey(for: mode) {
                UserDefaults.standard.set(currentId, forKey: key)
            }
            return
        }
        let previousId = self.currentId
        if let previousId, previousId != currentId {
            // AirPlay player is still on the prior item until `present` runs next.
            VideoResumeStore.shared.parkLeavingVideoIfNeeded(itemId: previousId)
        }
        self.currentId = currentId
        if let key = currentIdKey() {
            UserDefaults.standard.set(currentId, forKey: key)
        }
        delegate?.libraryStoreDidUpdateCurrent(self)
    }

    func updatePlayback(currentId: String?, isPlaying: Bool, position: Double, duration: Double,
                        mode: EclipseShareProtocol.LibraryMode = ExternalOutputSettings.libraryMode) {
        guard mode == activeLibraryMode else { return }
        let newState = PlaybackState(itemId: currentId, isPlaying: isPlaying,
                                     currentTime: position, duration: duration)
        guard newState != playback else { return }
        playback = newState
        delegate?.libraryStoreDidUpdatePlayback(self)
    }

    /// - Parameter isChosen: The owner picked this frame (Choose Thumbnail…), so it is
    ///   kept even when it is dark. Other dark video posters are rebuilt from the file.
    func setThumbnail(_ image: UIImage, forId id: String, isChosen: Bool = false) {
        ensureLibraryIdentity()
        ensureThumbnailDirectory()
        failedDiskLoads.remove(id)
        let thumb = ThumbnailDecoder.downsample(image)
        thumbnails[id] = thumb
        persistThumbnail(thumb, forId: id, isFinal: isChosen)
        notifyThumbnailUpdated(for: id, image: thumb)
    }

    /// Notifies the grid delegate and any other observers (e.g. Slideshow editor).
    /// - Parameter image: The new picture; nil when loading gave up.
    private func notifyThumbnailUpdated(for id: String, image: UIImage?) {
        delegate?.libraryStore(self, didUpdateThumbnailFor: id)
        var info: [String: Any] = [Self.thumbnailIdKey: id]
        if let image { info[Self.thumbnailImageKey] = image }
        NotificationCenter.default.post(
            name: Self.thumbnailDidChangeNotification,
            object: self,
            userInfo: info
        )
    }

    /// Updates loop / mute / cross-fade for a video and persists the manifest
    /// (local + pending upload).
    func updateVideoSetting(
        id: String,
        isLooping: Bool?,
        isMuted: Bool?,
        crossfadesLoop: Bool? = nil,
        endAction: VideoEndAction? = nil
    ) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        var item = items[index]
        guard item.isVideo else { return }
        var changed = false
        if let endAction {
            // Loop rides on the synced flag; the others turn it off.
            let loops = endAction == .loop
            if item.isLooping != loops {
                item.isLooping = loops
                changed = true
            }
            let stored: String? = endAction == .pause ? nil : endAction.rawValue
            if item.endAction != stored {
                item.endAction = stored
                changed = true
            }
        } else if let isLooping, item.isLooping != isLooping {
            item.isLooping = isLooping
            // A change from elsewhere (iCloud) overrides the phone-only choice.
            item.endAction = isLooping ? VideoEndAction.loop.rawValue : nil
            changed = true
        }
        if let isMuted, item.isMuted != isMuted {
            item.isMuted = isMuted
            changed = true
        }
        if let crossfadesLoop, (item.crossfadesLoop ?? false) != crossfadesLoop {
            item.crossfadesLoop = crossfadesLoop
            changed = true
        }
        guard changed else { return }
        items[index] = item
        persistManifest()
        PendingUploadStore.shared.update(item, mode: activeLibraryMode)
        delegate?.libraryStoreDidUpdateItems(self)
    }

    /// Writes known file durations onto video items that were ingested with `0`.
    /// - Parameter replacingExisting: Overwrite a known length too (after a Trim);
    ///   by default only videos with no length yet are filled in.
    func applyVideoDurations(_ durations: [String: Double], replacingExisting: Bool = false) {
        var changed = false
        for (id, seconds) in durations {
            guard seconds > 0.05,
                  let index = items.firstIndex(where: { $0.id == id }) else { continue }
            let item = items[index]
            guard item.isVideo, replacingExisting || item.duration <= 0 else { continue }
            let updated = LibraryItemDTO(
                id: item.id,
                name: item.name,
                isVideo: item.isVideo,
                duration: seconds,
                isLooping: item.isLooping,
                isMuted: item.isMuted,
                crossfadesLoop: item.crossfadesLoop,
                endAction: item.endAction,
                isAvailable: item.isAvailable
            )
            items[index] = updated
            PendingUploadStore.shared.update(updated, mode: activeLibraryMode)
            changed = true
        }
        guard changed else { return }
        persistManifest()
        delegate?.libraryStoreDidUpdateItems(self)
    }

    /// Clears all mirrored state for a single Apple TV (both modes).
    func reset(tvName: String) {
        let hash = Self.stableHash(tvName)
        for mode in EclipseShareProtocol.LibraryMode.allCases {
            UserDefaults.standard.removeObject(forKey: itemsKeyPrefix + hash + "." + mode.rawValue)
            UserDefaults.standard.removeObject(forKey: currentIdKeyPrefix + hash + "." + mode.rawValue)
            UserDefaults.standard.removeObject(forKey: tvIdsKeyPrefix + hash + "." + mode.rawValue)
        }
        // Legacy unscoped keys
        UserDefaults.standard.removeObject(forKey: itemsKeyPrefix + hash)
        UserDefaults.standard.removeObject(forKey: currentIdKeyPrefix + hash)
        try? FileManager.default.removeItem(
            at: baseThumbnailDirectory.appendingPathComponent(hash, isDirectory: true)
        )

        guard tvName == activeTVName else { return }
        items = []
        tvManifestIds = []
        currentId = nil
        thumbnails.removeAll()
        pendingDiskLoads.removeAll()
        diskLoadAttempts.removeAll()
        failedDiskLoads.removeAll()
        delegate?.libraryStoreDidUpdateItems(self)
        delegate?.libraryStoreDidUpdateCurrent(self)
    }

    // MARK: - Persistence

    private func loadPersistedManifest() {
        items = []
        tvManifestIds = []
        currentId = nil
        guard let itemsKey = itemsKey(), let currentIdKey = currentIdKey() else { return }
        loadTVManifestIds()
        if let data = UserDefaults.standard.data(forKey: itemsKey),
           let decoded = try? JSONDecoder().decode([LibraryItemDTO].self, from: data) {
            items = decoded
        }
        currentId = UserDefaults.standard.string(forKey: currentIdKey)
    }

    private func persistManifest() {
        persistBucket(items: items, currentId: currentId, mode: activeLibraryMode)
    }

    private func persistBucket(items: [LibraryItemDTO],
                               currentId: String?,
                               mode: EclipseShareProtocol.LibraryMode) {
        guard let itemsKey = itemsKey(for: mode),
              let currentIdKey = currentIdKey(for: mode) else { return }
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: itemsKey)
        }
        UserDefaults.standard.set(currentId, forKey: currentIdKey)
    }

    private func persistThumbnail(_ image: UIImage, forId id: String, isFinal: Bool = false) {
        guard let url = thumbnailFileURL(for: id) else { return }
        ioQueue.async { [logger] in
            // Sniffed on read, so a see-through poster can be PNG under the .jpg name.
            guard let data = MediaValidator.stillData(for: image, jpegQuality: 0.7)?.data else { return }
            do {
                // iOS may have emptied Caches, folder included, since launch.
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(), withIntermediateDirectories: true
                )
                try data.write(to: url, options: [.atomic])
                let marker = Self.finalMarkerURL(for: url)
                if isFinal {
                    try Data().write(to: marker)
                } else {
                    try? FileManager.default.removeItem(at: marker)
                }
            } catch {
                logger.error(
                    "Failed to persist thumbnail for \(id, privacy: .public): \(error.localizedDescription)"
                )
                return
            }
            Task { @MainActor in
                // Batch import can evict NSCache before this write finishes.
                guard self.thumbnails[id] == nil else { return }
                self.thumbnails[id] = image
                self.notifyThumbnailUpdated(for: id, image: image)
            }
        }
    }

    private func pruneDiskThumbnails(keeping liveIds: Set<String>) {
        guard let directory = activeThumbnailDirectory() else { return }
        let liveFileNames = Set(liveIds.flatMap {
            ["\(Self.stableHash($0)).jpg", "\(Self.stableHash($0)).keep"]
        })
        ioQueue.async {
            guard let files = try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: nil
            ) else { return }
            for file in files where !liveFileNames.contains(file.lastPathComponent) {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    /// Reads the active TV's saved manifest ids for the active mode. Every path that
    /// fills `items` from a cache calls this, so the iCloud merge that follows can
    /// tell the TV's rows from the phone's.
    private func loadTVManifestIds() {
        guard let key = tvIdsKey(),
              let ids = UserDefaults.standard.stringArray(forKey: key) else {
            tvManifestIds = []
            return
        }
        tvManifestIds = Set(ids)
    }

    private func persistTVManifestIds(_ ids: Set<String>,
                                      mode: EclipseShareProtocol.LibraryMode) {
        guard let key = tvIdsKey(for: mode) else { return }
        UserDefaults.standard.set(ids.sorted(), forKey: key)
    }

    // MARK: - Key & Path Helpers

    private func tvIdsKey(for mode: EclipseShareProtocol.LibraryMode? = nil) -> String? {
        guard let name = activeTVName else { return nil }
        let m = mode ?? activeLibraryMode
        return tvIdsKeyPrefix + Self.stableHash(name) + "." + m.rawValue
    }

    private func itemsKey(for mode: EclipseShareProtocol.LibraryMode? = nil) -> String? {
        guard let name = activeTVName else { return nil }
        let m = mode ?? activeLibraryMode
        return itemsKeyPrefix + Self.stableHash(name) + "." + m.rawValue
    }

    private func currentIdKey(for mode: EclipseShareProtocol.LibraryMode? = nil) -> String? {
        guard let name = activeTVName else { return nil }
        let m = mode ?? activeLibraryMode
        return currentIdKeyPrefix + Self.stableHash(name) + "." + m.rawValue
    }

    private func activeThumbnailDirectory() -> URL? {
        guard let name = activeTVName else { return nil }
        return baseThumbnailDirectory
            .appendingPathComponent(Self.stableHash(name), isDirectory: true)
            .appendingPathComponent(activeLibraryMode.directoryName, isDirectory: true)
    }

    private func ensureThumbnailDirectory() {
        guard let directory = activeThumbnailDirectory() else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    private func thumbnailFileURL(for id: String) -> URL? {
        guard let directory = activeThumbnailDirectory() else { return nil }
        return directory.appendingPathComponent("\(Self.stableHash(id)).jpg")
    }

    /// Migrates legacy `…items.<hash>` / `…currentId.<hash>` → `.landscape`.
    private func migrateLegacyKeysIfNeeded(for tvName: String) {
        let hash = Self.stableHash(tvName)
        let legacyItems = itemsKeyPrefix + hash
        let landscapeItems = legacyItems + "." + EclipseShareProtocol.LibraryMode.landscape.rawValue
        if UserDefaults.standard.data(forKey: landscapeItems) == nil,
           let data = UserDefaults.standard.data(forKey: legacyItems) {
            UserDefaults.standard.set(data, forKey: landscapeItems)
            UserDefaults.standard.removeObject(forKey: legacyItems)
            logger.info("Migrated companion items → landscape for \(tvName, privacy: .public)")
        }
        let legacyCurrent = currentIdKeyPrefix + hash
        let landscapeCurrent = legacyCurrent + "." + EclipseShareProtocol.LibraryMode.landscape.rawValue
        if UserDefaults.standard.object(forKey: landscapeCurrent) == nil,
           let value = UserDefaults.standard.string(forKey: legacyCurrent) {
            UserDefaults.standard.set(value, forKey: landscapeCurrent)
            UserDefaults.standard.removeObject(forKey: legacyCurrent)
        }

        // Move flat thumbs under `<hash>/` into `<hash>/Landscape/`.
        let tvDir = baseThumbnailDirectory.appendingPathComponent(hash, isDirectory: true)
        let landscapeDir = tvDir.appendingPathComponent(
            EclipseShareProtocol.LibraryMode.landscape.directoryName, isDirectory: true
        )
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: tvDir, includingPropertiesForKeys: [.isDirectoryKey]
        ) else { return }
        try? FileManager.default.createDirectory(at: landscapeDir, withIntermediateDirectories: true)
        for url in contents {
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDir { continue }
            let dest = landscapeDir.appendingPathComponent(url.lastPathComponent)
            if FileManager.default.fileExists(atPath: dest.path) {
                try? FileManager.default.removeItem(at: url)
            } else {
                try? FileManager.default.moveItem(at: url, to: dest)
            }
        }
    }

    private static func stableHash(_ string: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        let prime: UInt64 = 0x100000001b3
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* prime
        }
        return String(hash, radix: 16, uppercase: false)
    }
}
