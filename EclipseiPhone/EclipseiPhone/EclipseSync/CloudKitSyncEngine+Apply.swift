//
//  CloudKitSyncEngine+Apply.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import CloudKit
import Foundation

// MARK: - Remote apply

extension CloudKitSyncEngine {

    /// Applies fetched records. Children (media / pages / slideshows) first, then Shows.
    func applyFetchedModifications(_ records: [CKRecord]) async {
        let wasApplying = isApplyingRemote
        let controllerWasApplying = EclipseSyncController.shared.isApplyingRemote
        isApplyingRemote = true
        EclipseSyncController.shared.isApplyingRemote = true
        defer {
            isApplyingRemote = wasApplying
            EclipseSyncController.shared.isApplyingRemote = controllerWasApplying
        }
        let shows = records.filter { $0.recordType == CloudKitSchema.RecordType.show }
        let children = records.filter { $0.recordType != CloudKitSchema.RecordType.show }
        for record in children {
            rememberLastKnown(record)
            applyChildRecord(record)
        }
        for record in shows {
            rememberLastKnown(record)
            applyRemoteShow(record)
        }
    }

    func applyChildRecord(_ record: CKRecord) {
        // A note edited here and not yet sent must not be overwritten by the older
        // server copy; the pending save will carry it up.
        CloudKitRecordMapper.applyRemoteCardNote(
            from: record,
            hasPendingLocalEdits: engine?.state.pendingRecordZoneChanges
                .contains(.saveRecord(record.recordID)) ?? false
        )
        switch record.recordType {
        case CloudKitSchema.RecordType.mediaItem:
            applyRemoteMedia(record)
        case CloudKitSchema.RecordType.pdfDoc:
            if let doc = CloudKitRecordMapper.savedPDF(from: record) {
                PDFStore.shared.applyRemote(
                    doc,
                    assetURL: CloudKitRecordMapper.pdfAssetURL(from: record)
                )
            }
        case CloudKitSchema.RecordType.webPage:
            if let page = CloudKitRecordMapper.webPage(from: record) {
                WebPageStore.shared.applyRemote(page)
            }
        case CloudKitSchema.RecordType.slideshow:
            if let show = CloudKitRecordMapper.slideshow(from: record) {
                SlideshowStore.shared.applyRemote(show)
            }
        case CloudKitSchema.RecordType.countdown:
            if let item = CloudKitRecordMapper.countdown(from: record) {
                CountdownStore.shared.applyRemote(item)
            }
        case CloudKitSchema.RecordType.templateCard:
            // Unknown template kind or bad config (newer Mac): skip, never crash.
            if let card = CloudKitRecordMapper.templateCard(from: record) {
                TemplateCardStore.shared.applyRemote(card)
            }
        case CloudKitSchema.RecordType.livePoll:
            if let item = CloudKitRecordMapper.livePoll(from: record) {
                LivePollStore.shared.applyRemote(item)
            }
        case CloudKitSchema.RecordType.prompter:
            // Only this user's own unparented record: a script never arrives through
            // a share, and a parented one would mean a newer build broke the rule.
            if CloudKitRecordMapper.isPrivateToMe(record),
               let entry = CloudKitRecordMapper.prompterScript(from: record) {
                PrompterScriptStore.shared.applyRemote(entry)
            }
        case CloudKitSchema.RecordType.background:
            LogoStore.shared.applyRemote(
                assetURL: CloudKitRecordMapper.backgroundAssetURL(from: record)
            )
        case CloudKitSchema.RecordType.screensaver:
            ScreensaverStore.shared.applyRemote(
                kind: CloudKitRecordMapper.screensaverKind(from: record),
                assetURL: CloudKitRecordMapper.screensaverAssetURL(from: record),
                posterURL: CloudKitRecordMapper.screensaverPosterURL(from: record)
            )
        case CloudKitSchema.RecordType.cameraFrame:
            applyRemoteCameraFrame(record)
        case CloudKitSchema.RecordType.cameraSettings:
            applyRemoteCameraSettings(record)
        case CloudKitSchema.RecordType.cutawayStill:
            applyRemoteCutaway(record)
        default:
            applyRemoteMusic(record)
        }
    }

    func applyRemoteShow(_ record: CKRecord) {
        guard let remote = CloudKitRecordMapper.album(from: record) else { return }
        let remoteModified = CloudKitRecordMapper.showModifiedAt(from: record)
        if let local = LocalAlbumStore.shared.albumIncludingPendingDelete(id: remote.id) {
            let localModified = showModified(id: local.id)
            let merged = CloudKitConflictResolver.mergeShows(
                local: local,
                localModified: localModified,
                remote: remote,
                remoteModified: remoteModified
            )
            let winning = max(localModified, remoteModified)
            LocalAlbumStore.shared.applySynced(merged, modifiedAt: winning)
            rememberShowModified(id: remote.id, at: winning)
        } else {
            LocalAlbumStore.shared.applySynced(remote, modifiedAt: remoteModified)
            rememberShowModified(id: remote.id, at: remoteModified)
        }
        learnShareRoot(from: record)
    }

    func applyRemoteMedia(_ record: CKRecord) {
        // Preferences the user changed here have not reached the server yet, so the
        // record being applied is the older one — see `applyRemoteMediaPrefs`.
        CloudKitRemoteMediaApply.apply(
            record,
            hasPendingLocalPrefs: mediaDirty.contains(record.recordID.recordName),
            wasEvictedByUser: evictedMedia.contains(record.recordID.recordName)
        )
    }

    private func applyRemoteCameraFrame(_ record: CKRecord) {
        guard let uuid = UUID(uuidString: record.recordID.recordName),
              let orientation = CloudKitRecordMapper.cameraFrameOrientation(from: record),
              let assetURL = CloudKitRecordMapper.cameraFrameAssetURL(from: record)
        else { return }
        CameraFrameStore.shared.applyRemote(
            id: uuid,
            orientation: orientation,
            createdAt: CloudKitRecordMapper.cameraFrameCreatedAt(from: record),
            name: CloudKitRecordMapper.cameraFrameName(from: record),
            assetURL: assetURL
        )
    }

    private func applyRemoteCameraSettings(_ record: CKRecord) {
        guard let orientation = CloudKitRecordMapper.cameraSettingsOrientation(from: record)
        else { return }
        CameraFrameStore.shared.applyRemoteSettings(
            orientation: orientation,
            enabledIds: CloudKitRecordMapper.cameraSettingsEnabledIds(from: record),
            selectedId: CloudKitRecordMapper.cameraSettingsSelectedId(from: record)
        )
    }

    private func applyRemoteCutaway(_ record: CKRecord) {
        guard let uuid = UUID(uuidString: record.recordID.recordName),
              let assetURL = CloudKitRecordMapper.cutawayAssetURL(from: record)
        else { return }
        CameraAlternateStillStore.shared.applyRemote(
            id: uuid,
            createdAt: CloudKitRecordMapper.cutawayCreatedAt(from: record),
            assetURL: assetURL
        )
    }

    /// Marks sent records synced and caches them for tagged updates.
    func noteSavedRecord(_ saved: CKRecord) {
        rememberLastKnown(saved)
        markLocalRecordSynced(saved)
        account.clearQuotaPause()
    }
}
