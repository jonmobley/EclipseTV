//
//  CloudKitRecordMapper.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import CloudKit
import Foundation

/// Maps between local Show / capture models and CloudKit records.
enum CloudKitRecordMapper {

    // MARK: - Show

    /// Builds a Show `CKRecord` (share root). Does not attach a share.
    static func makeShowRecord(
        from album: LocalAlbum,
        existing: CKRecord? = nil,
        modifiedAt: Date = Date()
    ) -> CKRecord {
        let record = existing ?? CKRecord(
            recordType: CloudKitSchema.RecordType.show,
            recordID: CloudKitSchema.showRecordID(for: album.id)
        )
        record[CloudKitSchema.ShowKey.name] = album.name as CKRecordValue
        record[CloudKitSchema.ShowKey.orientation] = album.orientation.rawValue as CKRecordValue
        setStringList(album.itemIds, forKey: CloudKitSchema.ShowKey.itemIds, on: record)
        // Not routed through `setStringList`: nil and empty mean different things here
        // (`resolvedSurfaceIds` falls back to tools-then-members only for nil).
        if let surface = album.surfaceIds {
            record[CloudKitSchema.ShowKey.surfaceIds] = surface as CKRecordValue
        } else {
            record[CloudKitSchema.ShowKey.surfaceIds] = nil
        }
        if let cover = album.coverId {
            record[CloudKitSchema.ShowKey.coverId] = cover as CKRecordValue
        } else {
            record[CloudKitSchema.ShowKey.coverId] = nil
        }
        record[CloudKitSchema.ShowKey.createdAt] = album.createdAt as CKRecordValue
        record[CloudKitSchema.ShowKey.modifiedAt] = modifiedAt as CKRecordValue
        // Practice Mode is always on; older builds still read this as their switch.
        record[CloudKitSchema.ShowKey.previewsWhenDisconnected] = true as CKRecordValue
        record[CloudKitSchema.ShowKey.cardTitlesShown] = album.cardTitlesShown as CKRecordValue
        setStringList(
            album.deletedItemIds,
            forKey: CloudKitSchema.ShowKey.deletedItemIds,
            on: record
        )
        setStringList(
            album.deletedSurfaceIds,
            forKey: CloudKitSchema.ShowKey.deletedSurfaceIds,
            on: record
        )
        if let size = album.screenSize {
            record[CloudKitSchema.ShowKey.screenWidth] = size.width as CKRecordValue
            record[CloudKitSchema.ShowKey.screenHeight] = size.height as CKRecordValue
        } else {
            record[CloudKitSchema.ShowKey.screenWidth] = nil
            record[CloudKitSchema.ShowKey.screenHeight] = nil
        }
        return record
    }

    /// Writes a string list, clearing the field rather than writing an empty one.
    ///
    /// CloudKit infers a field's type from the first value it ever sees, and an empty
    /// list carries no element type, so the save is rejected outright: *"cannot use an
    /// empty list to initialize a new field"*. That bites every newly added list field
    /// until some device happens to write a non-empty value, and the rejection fails
    /// the record — so a Show with nothing deleted yet could never sync at all, taking
    /// media preferences (custom framing included) down with it.
    ///
    /// Only safe for fields whose reader defaults a missing value to `[]`.
    static func setStringList(
        _ values: [String],
        forKey key: String,
        on record: CKRecord
    ) {
        if values.isEmpty {
            record[key] = nil
        } else {
            record[key] = values as CKRecordValue
        }
    }

    /// Local album from a Show record.
    static func album(from record: CKRecord) -> LocalAlbum? {
        guard record.recordType == CloudKitSchema.RecordType.show,
              let uuid = UUID(uuidString: record.recordID.recordName),
              let name = record[CloudKitSchema.ShowKey.name] as? String
        else { return nil }
        let itemIds = (record[CloudKitSchema.ShowKey.itemIds] as? [String]) ?? []
        let surfaceIds = record[CloudKitSchema.ShowKey.surfaceIds] as? [String]
        let coverId = record[CloudKitSchema.ShowKey.coverId] as? String
        let rawOrientation = record[CloudKitSchema.ShowKey.orientation] as? String
        let orientation = ExternalOutputOrientation.resolved(fromStored: rawOrientation)
        let createdAt = (record[CloudKitSchema.ShowKey.createdAt] as? Date) ?? Date()
        let cardTitlesShown =
            (record[CloudKitSchema.ShowKey.cardTitlesShown] as? Bool) ?? true
        let deletedItemIds =
            (record[CloudKitSchema.ShowKey.deletedItemIds] as? [String]) ?? []
        let deletedSurfaceIds =
            (record[CloudKitSchema.ShowKey.deletedSurfaceIds] as? [String]) ?? []
        var screenSize: ShowScreenSize?
        if let width = record[CloudKitSchema.ShowKey.screenWidth] as? Int,
           let height = record[CloudKitSchema.ShowKey.screenHeight] as? Int {
            screenSize = ShowScreenSize(width: width, height: height)
        }
        return LocalAlbum(
            id: uuid,
            name: UserDisplayName.clamp(name),
            itemIds: itemIds,
            coverId: coverId,
            orientation: orientation,
            screenSize: screenSize,
            createdAt: createdAt,
            surfaceIds: surfaceIds,
            cardTitlesShown: cardTitlesShown,
            deletedItemIds: deletedItemIds,
            deletedSurfaceIds: deletedSurfaceIds
        )
    }

    static func showModifiedAt(from record: CKRecord) -> Date {
        (record[CloudKitSchema.ShowKey.modifiedAt] as? Date)
            ?? record.modificationDate
            ?? Date.distantPast
    }

    // MARK: - MediaItem

    /// Builds a MediaItem record. Always writes `showId`; sets `parent` only
    /// when `attachAsShareChild` is true (the Show is a `CKShare` root).
    @MainActor
    static func makeMediaRecord(
        from capture: CaptureRecord,
        existing: CKRecord? = nil,
        assetURL: URL? = nil,
        modifiedAt: Date = Date(),
        showId: UUID? = nil,
        attachAsShareChild: Bool = false
    ) -> CKRecord {
        let record = existing ?? CKRecord(
            recordType: CloudKitSchema.RecordType.mediaItem,
            recordID: CloudKitSchema.mediaRecordID(for: capture.id)
        )
        record[CloudKitSchema.MediaKey.isVideo] = capture.isVideo as CKRecordValue
        record[CloudKitSchema.MediaKey.duration] = capture.duration as CKRecordValue
        record[CloudKitSchema.MediaKey.capturedAt] = capture.capturedAt as CKRecordValue
        record[CloudKitSchema.MediaKey.orientation] =
            capture.orientation.rawValue as CKRecordValue
        record[CloudKitSchema.MediaKey.fileExtension] =
            capture.fileExtension as CKRecordValue
        record[CloudKitSchema.MediaKey.modifiedAt] = modifiedAt as CKRecordValue
        record[CloudKitSchema.MediaKey.provenance] = "captured" as CKRecordValue
        record[CloudKitSchema.MediaKey.libraryId] =
            capture.libraryFileName as CKRecordValue
        applyMediaPrefs(to: record, libraryId: capture.libraryFileName, isVideo: capture.isVideo)
        if let hash = capture.contentHash {
            record[CloudKitSchema.MediaKey.contentHash] = hash as CKRecordValue
        }
        applyShowLink(
            to: record,
            showId: showId ?? capture.showId,
            showIdKey: CloudKitSchema.MediaKey.showId,
            attachAsShareChild: attachAsShareChild
        )
        keepNotePrivate(record)
        if let assetURL {
            record[CloudKitSchema.MediaKey.asset] = CKAsset(fileURL: assetURL)
        }
        return record
    }

    /// Builds a MediaItem for a Photos import (stays Multipeer-sendable locally).
    @MainActor
    static func makeImportedMediaRecord(
        from importRecord: ImportedMediaRecord,
        existing: CKRecord? = nil,
        assetURL: URL? = nil,
        modifiedAt: Date = Date(),
        showId: UUID? = nil,
        attachAsShareChild: Bool = false
    ) -> CKRecord {
        let record = existing ?? CKRecord(
            recordType: CloudKitSchema.RecordType.mediaItem,
            recordID: CloudKitSchema.mediaRecordID(for: importRecord.cloudId)
        )
        record[CloudKitSchema.MediaKey.isVideo] = importRecord.isVideo as CKRecordValue
        record[CloudKitSchema.MediaKey.duration] = importRecord.duration as CKRecordValue
        record[CloudKitSchema.MediaKey.capturedAt] = importRecord.capturedAt as CKRecordValue
        record[CloudKitSchema.MediaKey.orientation] =
            importRecord.orientation.rawValue as CKRecordValue
        record[CloudKitSchema.MediaKey.fileExtension] =
            importRecord.fileExtension as CKRecordValue
        record[CloudKitSchema.MediaKey.modifiedAt] = modifiedAt as CKRecordValue
        record[CloudKitSchema.MediaKey.provenance] = "imported" as CKRecordValue
        record[CloudKitSchema.MediaKey.libraryId] =
            importRecord.libraryId as CKRecordValue
        if let name = importRecord.displayName {
            record[CloudKitSchema.MediaKey.displayName] = name as CKRecordValue
        }
        applyMediaPrefs(
            to: record,
            libraryId: importRecord.libraryId,
            isVideo: importRecord.isVideo
        )
        applyShowLink(
            to: record,
            showId: showId ?? importRecord.showId,
            showIdKey: CloudKitSchema.MediaKey.showId,
            attachAsShareChild: attachAsShareChild
        )
        keepNotePrivate(record)
        if let assetURL {
            record[CloudKitSchema.MediaKey.asset] = CKAsset(fileURL: assetURL)
        }
        return record
    }

    /// Writes Fit / loop / mute from local prefs onto a MediaItem record.
    @MainActor
    static func applyMediaPrefs(
        to record: CKRecord,
        libraryId: String,
        isVideo: Bool
    ) {
        record[CloudKitSchema.MediaKey.fitMode] =
            MediaFitSettings.mode(forId: libraryId).rawValue as CKRecordValue
        if let note = MediaNoteStore.cloudValue(forId: libraryId) {
            record[CloudKitSchema.MediaKey.note] = note as CKRecordValue
        }
        if let framing = MediaFramingStore.framing(forId: libraryId) {
            record[CloudKitSchema.MediaKey.framing] = framing.asArray as CKRecordValue
        } else {
            record[CloudKitSchema.MediaKey.framing] = nil
        }
        if isVideo {
            let item = TVLibraryStore.shared.items.first { $0.id == libraryId }
            record[CloudKitSchema.MediaKey.isLooping] =
                (item?.isLooping ?? false) as CKRecordValue
            record[CloudKitSchema.MediaKey.videoEndAction] = VideoEndAction.resolve(
                isLooping: item?.isLooping, stored: item?.endAction
            ).rawValue as CKRecordValue
            record[CloudKitSchema.MediaKey.isMuted] =
                (item?.isMuted ?? false) as CKRecordValue
        } else {
            record[CloudKitSchema.MediaKey.isLooping] = nil
            record[CloudKitSchema.MediaKey.isMuted] = nil
        }
    }

    /// Presenter notes are private: a record riding with a shared Show (it has
    /// a `parent`) never carries one, so collaborators can't read it.
    static func keepNotePrivate(_ record: CKRecord) {
        if record.parent != nil { record[CloudKitSchema.MediaKey.note] = nil }
    }

    /// Whether a fetched record is this user's own, unshared one (notes from a
    /// Show someone shared with us are not ours to take).
    static func isPrivateToMe(_ record: CKRecord) -> Bool {
        record.parent == nil && record.recordID.zoneID.ownerName == CKCurrentUserDefaultName
    }

    /// Writes `showId` as a regular field. Sets `parent` only for share roots.
    static func applyShowLink(
        to record: CKRecord,
        showId: UUID?,
        showIdKey: String,
        attachAsShareChild: Bool
    ) {
        guard let showId else {
            record[showIdKey] = nil
            record.parent = nil
            return
        }
        record[showIdKey] = showId.uuidString as CKRecordValue
        if attachAsShareChild {
            record.parent = CKRecord.Reference(
                recordID: CloudKitSchema.showRecordID(for: showId),
                action: .none
            )
        } else {
            record.parent = nil
        }
    }

    /// Capture from a MediaItem record (asset not downloaded here).
    static func capture(from record: CKRecord) -> CaptureRecord? {
        guard record.recordType == CloudKitSchema.RecordType.mediaItem else { return nil }
        let provenance = (record[CloudKitSchema.MediaKey.provenance] as? String) ?? "captured"
        guard provenance != "imported" else { return nil }
        let id = record.recordID.recordName
        let isVideo = (record[CloudKitSchema.MediaKey.isVideo] as? Bool) ?? false
        let duration = (record[CloudKitSchema.MediaKey.duration] as? Double) ?? 0
        let capturedAt = (record[CloudKitSchema.MediaKey.capturedAt] as? Date) ?? Date()
        let rawOrientation = record[CloudKitSchema.MediaKey.orientation] as? String
        let orientation = ExternalOutputOrientation.resolved(fromStored: rawOrientation)
        let ext = (record[CloudKitSchema.MediaKey.fileExtension] as? String)
            ?? (isVideo ? "mov" : "jpg")
        let showRaw = record[CloudKitSchema.MediaKey.showId] as? String
        let showId = showRaw.flatMap(UUID.init(uuidString:))
        let hash = record[CloudKitSchema.MediaKey.contentHash] as? String
        return CaptureRecord(
            id: id,
            isVideo: isVideo,
            duration: duration,
            capturedAt: capturedAt,
            orientation: orientation,
            showId: showId,
            contentHash: hash,
            fileExtension: ext,
            syncState: .remoteOnly
        )
    }

    /// Import registry row from a MediaItem with `provenance == imported`.
    static func importedMedia(from record: CKRecord) -> ImportedMediaRecord? {
        guard record.recordType == CloudKitSchema.RecordType.mediaItem else { return nil }
        let provenance = record[CloudKitSchema.MediaKey.provenance] as? String
        guard provenance == "imported" else { return nil }
        let cloudId = record.recordID.recordName
        let isVideo = (record[CloudKitSchema.MediaKey.isVideo] as? Bool) ?? false
        let ext = (record[CloudKitSchema.MediaKey.fileExtension] as? String)
            ?? (isVideo ? "mov" : "jpg")
        let libraryId = (record[CloudKitSchema.MediaKey.libraryId] as? String)
            ?? LocalMediaStore.canonicalFileName(forId: "\(cloudId).\(ext)")
        let duration = (record[CloudKitSchema.MediaKey.duration] as? Double) ?? 0
        let capturedAt = (record[CloudKitSchema.MediaKey.capturedAt] as? Date) ?? Date()
        let rawOrientation = record[CloudKitSchema.MediaKey.orientation] as? String
        let orientation = ExternalOutputOrientation.resolved(fromStored: rawOrientation)
        let showRaw = record[CloudKitSchema.MediaKey.showId] as? String
        let showId = showRaw.flatMap(UUID.init(uuidString:))
        let displayName = record[CloudKitSchema.MediaKey.displayName] as? String
        return ImportedMediaRecord(
            cloudId: cloudId,
            libraryId: libraryId,
            isVideo: isVideo,
            duration: duration,
            capturedAt: capturedAt,
            orientation: orientation,
            showId: showId,
            fileExtension: ext,
            displayName: displayName,
            syncState: .remoteOnly
        )
    }

    /// Applies Fit / framing / loop / mute from a MediaItem onto local prefs.
    ///
    /// - Parameter hasPendingLocalEdits: True when this record's preferences are still
    ///   waiting to upload. Preference fields carry no timestamp of their own, so there
    ///   is no clock to merge on: the record on the server is simply older than what
    ///   the user just chose here, and applying it would silently revert a custom crop
    ///   the moment anything triggered a fetch. The pending save is the newer truth, so
    ///   leave local prefs alone and let it win.
    @MainActor
    static func applyRemoteMediaPrefs(
        from record: CKRecord,
        libraryId: String,
        hasPendingLocalEdits: Bool = false
    ) {
        guard !hasPendingLocalEdits else { return }
        if let raw = record[CloudKitSchema.MediaKey.fitMode] as? String,
           let mode = MediaFitMode(rawValue: raw) {
            MediaFitSettings.setMode(mode, forId: libraryId)
        }
        // Only touch framing when the field is present so older records without it
        // don't wipe a locally saved custom position.
        if record[CloudKitSchema.MediaKey.framing] != nil {
            if let values = record[CloudKitSchema.MediaKey.framing] as? [Double],
               let framing = MediaFraming.fromArray(values) {
                MediaFramingStore.set(framing, forId: libraryId)
            } else {
                MediaFramingStore.clear(forId: libraryId)
            }
        }
        if isPrivateToMe(record), let note = record[CloudKitSchema.MediaKey.note] as? String {
            MediaNoteStore.applyRemote(note, forId: libraryId)
        }
        let isVideo = (record[CloudKitSchema.MediaKey.isVideo] as? Bool) ?? false
        guard isVideo else { return }
        let looping = record[CloudKitSchema.MediaKey.isLooping] as? Bool
        let muted = record[CloudKitSchema.MediaKey.isMuted] as? Bool
        let endAction = (record[CloudKitSchema.MediaKey.videoEndAction] as? String)
            .flatMap(VideoEndAction.init(rawValue:))
        guard looping != nil || muted != nil || endAction != nil else { return }
        TVLibraryStore.shared.updateVideoSetting(
            id: libraryId,
            isLooping: looping,
            isMuted: muted,
            endAction: endAction
        )
    }

    static func mediaAssetURL(from record: CKRecord) -> URL? {
        (record[CloudKitSchema.MediaKey.asset] as? CKAsset)?.fileURL
    }

    /// Whether a MediaItem record is an import (`provenance == imported`).
    static func isImportedMedia(_ record: CKRecord) -> Bool {
        (record[CloudKitSchema.MediaKey.provenance] as? String) == "imported"
    }
}
