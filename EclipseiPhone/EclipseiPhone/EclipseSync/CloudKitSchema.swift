//
//  CloudKitSchema.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import CloudKit
import Foundation

/// CloudKit record types, zone, and field keys for Eclipse Sync.
///
/// Show is the share root. Child records always store `showId` as a field;
/// CloudKit `parent` is set only when that Show is an actual `CKShare` root.
/// Setting `parent` on an unshared Show is rejected ("no chain protection info").
enum CloudKitSchema {

    /// Custom zone in the private database (required for sharing).
    static let zoneName = "EclipseLibrary"
    static let zoneID = CKRecordZone.ID(
        zoneName: zoneName,
        ownerName: CKCurrentUserDefaultName
    )

    /// Container matching the iPhone entitlements file.
    static let containerIdentifier = "iCloud.com.mobleypro.eclipse.EclipseiPhone"

    enum RecordType {
        static let show = "Show"
        static let mediaItem = "MediaItem"
        static let pdfDoc = "PDFDoc"
        static let webPage = "WebPage"
        static let slideshow = "Slideshow"
        static let countdown = "Countdown"
        /// Template card (Mac "card overlay"); same zone and parenting as Countdown.
        static let templateCard = "TemplateCard"
        static let livePoll = "LivePoll"
        static let background = "Background"
        static let screensaver = "Screensaver"
        static let cameraFrame = "CameraFrame"
        static let cameraSettings = "CameraSettings"
        static let cutawayStill = "CutawayStill"
        /// Per-Show Prompter script. Never parented, so it stays off shared Shows.
        static let prompter = "Prompter"
    }

    enum ShowKey {
        static let name = "name"
        static let orientation = "orientation"
        static let itemIds = "itemIds"
        /// Optional Show grid order (tool tokens + members). Missing → default tools.
        static let surfaceIds = "surfaceIds"
        static let coverId = "coverId"
        static let createdAt = "createdAt"
        static let modifiedAt = "modifiedAt"
        /// Practice Mode: live preview + Lock / Blackout when disconnected.
        static let previewsWhenDisconnected = "previewsWhenDisconnected"
        static let cardTitlesShown = "cardTitlesShown"
        /// Membership ids removed on a device — union merge subtracts these.
        static let deletedItemIds = "deletedItemIds"
        /// Surface ids removed on a device (tools / slideshow tokens).
        static let deletedSurfaceIds = "deletedSurfaceIds"
        /// The Show's own custom screen size. Both written only when the Show has
        /// one, so Shows without one save even before the fields are deployed.
        static let screenWidth = "screenWidth"
        static let screenHeight = "screenHeight"
    }

    enum MediaKey {
        static let isVideo = "isVideo"
        static let duration = "duration"
        static let capturedAt = "capturedAt"
        static let contentHash = "contentHash"
        static let orientation = "orientation"
        static let fileExtension = "fileExtension"
        static let asset = "asset"
        static let showId = "showId"
        static let modifiedAt = "modifiedAt"
        /// `imported` or `captured`. Missing → captured (legacy).
        static let provenance = "provenance"
        static let displayName = "displayName"
        /// Show membership / LocalMedia filename (imports; optional for captures).
        static let libraryId = "libraryId"
        static let fitMode = "fitMode"
        /// Normalized crop `[x, y, width, height]` for custom still framing. Missing → none.
        static let framing = "framing"
        static let isLooping = "isLooping"
        /// `pause` / `loop` / `next` / `screensaver` (same as the Mac). Absent on
        /// records from older apps, which only know `isLooping`.
        static let videoEndAction = "videoEndAction"
        static let isMuted = "isMuted"
        /// Presenter note (`""` = deleted; absent = never set by any device).
        static let note = "note"
    }

    /// Fields shared by the card record types that carry a presenter note
    /// (`WebPage`, `PDFDoc`, `Slideshow`, `Countdown`, `LivePoll`). The record name
    /// is the card's UUID string, which is also its `MediaNoteStore` key.
    enum CardKey {
        /// Presenter note (`""` = deleted; absent = never set by any device).
        static let note = "note"
    }

    /// Record types that carry `CardKey.note`. Prompter and template cards do not.
    static let cardNoteRecordTypes: Set<String> = [
        RecordType.webPage, RecordType.pdfDoc, RecordType.slideshow,
        RecordType.countdown, RecordType.livePoll
    ]

    enum PDFKey {
        static let title = "title"
        static let createdAt = "createdAt"
        static let modifiedAt = "modifiedAt"
        static let asset = "asset"
        static let showId = "showId"
    }

    enum WebPageKey {
        static let title = "title"
        static let url = "url"
        static let createdAt = "createdAt"
        static let modifiedAt = "modifiedAt"
    }

    enum SlideshowKey {
        static let showId = "showId"
        static let name = "name"
        static let itemIds = "itemIds"
        static let coverId = "coverId"
        static let orientation = "orientation"
        static let autoplay = "autoplay"
        static let autoplaySeconds = "autoplaySeconds"
        static let loop = "loop"
        static let crossfade = "crossfade"
        static let showRibbonWhenLive = "showRibbonWhenLive"
        static let isFill = "isFill"
        static let createdAt = "createdAt"
        static let modifiedAt = "modifiedAt"
    }

    enum CountdownKey {
        static let showId = "showId"
        static let name = "name"
        static let duration = "duration"
        static let layoutCenterX = "layoutCenterX"
        static let layoutCenterY = "layoutCenterY"
        static let layoutScale = "layoutScale"
        static let background = "background"
        static let endAction = "endAction"
        static let createdAt = "createdAt"
        static let modifiedAt = "modifiedAt"
        /// `countdown`, `countUp` or `timeOfDay`; absent or unknown = countdown.
        static let mode = "mode"
        /// To Time target, minutes after midnight (0…1439).
        static let targetMinutes = "targetMinutes"
        /// To Time day `yyyy-MM-dd`; `""` or absent = today's occurrence.
        static let targetDay = "targetDay"
        /// IANA zone id; `""` or absent = the device's current zone.
        static let targetTimeZone = "targetTimeZone"
        /// Words above the digits; absent or `""` = none.
        static let caption = "caption"
        /// `card` (plate) or `simple` (digits only); absent = card.
        static let style = "style"
    }

    /// Fields of a `TemplateCard` record. Shared contract with the Mac:
    /// `config` is `OverlayCardConfig` JSON (`JSONEncoder` + `.sortedKeys`).
    enum TemplateCardKey {
        static let showId = "showId"
        static let name = "name"
        static let template = "template"
        static let config = "config"
        static let stackOrder = "stackOrder"
        static let createdAt = "createdAt"
        static let modifiedAt = "modifiedAt"
    }

    enum LivePollKey {
        static let showId = "showId"
        static let pollId = "pollId"
        static let title = "title"
        static let questionCount = "questionCount"
        static let createdAt = "createdAt"
        static let modifiedAt = "modifiedAt"
    }

    enum BackgroundKey {
        static let asset = "asset"
        static let modifiedAt = "modifiedAt"
    }

    enum ScreensaverKey {
        static let kind = "kind"
        static let asset = "asset"
        static let poster = "poster"
        static let modifiedAt = "modifiedAt"
    }

    enum CameraFrameKey {
        static let asset = "asset"
        static let orientation = "orientation"
        static let createdAt = "createdAt"
        /// Optional user name. Only written once a frame has one, so frames keep
        /// syncing before this field is deployed to the Production schema.
        static let name = "name"
        static let modifiedAt = "modifiedAt"
    }

    enum CameraSettingsKey {
        static let orientation = "orientation"
        static let enabledIds = "enabledIds"
        static let selectedId = "selectedId"
        static let modifiedAt = "modifiedAt"
    }

    enum CutawayKey {
        static let asset = "asset"
        static let createdAt = "createdAt"
        static let modifiedAt = "modifiedAt"
    }

    enum PrompterKey {
        static let showId = "showId"
        /// `""` = cleared; no record = never written by any device.
        static let script = "script"
        /// The script's own last-writer-wins clock (independent of the Show's).
        static let modifiedAt = "modifiedAt"
    }

    /// `UserDefaults` key holding a Show's last-modified LWW clock.
    ///
    /// Both the sync engine and `LocalAlbumStore` read and write this, so the prefix
    /// lives here rather than being spelled out in each.
    static func showModifiedKey(for id: UUID) -> String {
        "EclipseTV.cloudKit.showModified." + id.uuidString
    }

    /// Singleton Background record in the library zone.
    static let backgroundRecordName = "eclipse.background"
    /// Singleton Screensaver record in the library zone.
    static let screensaverRecordName = "eclipse.screensaver"

    /// Record ID for a Show in the library zone.
    static func showRecordID(for id: UUID) -> CKRecord.ID {
        CKRecord.ID(recordName: id.uuidString, zoneID: zoneID)
    }

    /// Record ID for a MediaItem (capture UUID / import cloud id) in the library zone.
    static func mediaRecordID(for id: String) -> CKRecord.ID {
        CKRecord.ID(recordName: id, zoneID: zoneID)
    }

    /// Record ID for a saved PDF in the library zone.
    static func pdfRecordID(for id: UUID) -> CKRecord.ID {
        CKRecord.ID(recordName: id.uuidString, zoneID: zoneID)
    }

    /// Record ID for a WebPage in the library zone.
    static func webPageRecordID(for id: UUID) -> CKRecord.ID {
        CKRecord.ID(recordName: id.uuidString, zoneID: zoneID)
    }

    /// Record ID for a Slideshow in the library zone.
    static func slideshowRecordID(for id: UUID) -> CKRecord.ID {
        CKRecord.ID(recordName: id.uuidString, zoneID: zoneID)
    }

    /// Record ID for a Countdown in the library zone.
    static func countdownRecordID(for id: UUID) -> CKRecord.ID {
        CKRecord.ID(recordName: id.uuidString, zoneID: zoneID)
    }

    /// Record ID for a TemplateCard in the library zone.
    static func templateCardRecordID(for id: UUID) -> CKRecord.ID {
        CKRecord.ID(recordName: id.uuidString, zoneID: zoneID)
    }

    /// Record ID for a Live Poll card in the library zone.
    static func livePollRecordID(for id: UUID) -> CKRecord.ID {
        CKRecord.ID(recordName: id.uuidString, zoneID: zoneID)
    }

    /// Singleton Background record ID.
    static var backgroundRecordID: CKRecord.ID {
        CKRecord.ID(recordName: backgroundRecordName, zoneID: zoneID)
    }

    /// Singleton Screensaver record ID.
    static var screensaverRecordID: CKRecord.ID {
        CKRecord.ID(recordName: screensaverRecordName, zoneID: zoneID)
    }

    /// Record ID for a camera frame PNG.
    static func cameraFrameRecordID(for id: UUID) -> CKRecord.ID {
        CKRecord.ID(recordName: id.uuidString, zoneID: zoneID)
    }

    /// Per-orientation camera ribbon settings.
    static func cameraSettingsRecordID(
        for orientation: ExternalOutputOrientation
    ) -> CKRecord.ID {
        CKRecord.ID(
            recordName: "eclipse.cameraSettings.\(orientation.rawValue)",
            zoneID: zoneID
        )
    }

    /// Record ID for a camera cutaway still.
    static func cutawayRecordID(for id: UUID) -> CKRecord.ID {
        CKRecord.ID(recordName: id.uuidString, zoneID: zoneID)
    }

    /// Prompter records are named `prompter-<showId>`. Tombstones carry no record
    /// type, so the prefix is how a deletion finds its store (like camera settings).
    static let prompterRecordNamePrefix = "prompter-"

    /// Record name of the Prompter record for `showId`.
    static func prompterRecordName(for showId: UUID) -> String {
        prompterRecordNamePrefix + showId.uuidString
    }

    /// Record ID for a Show's Prompter script in the library zone.
    static func prompterRecordID(for showId: UUID) -> CKRecord.ID {
        CKRecord.ID(recordName: prompterRecordName(for: showId), zoneID: zoneID)
    }

    /// The Show id in a `prompter-<showId>` record name, or nil for any other name.
    static func prompterShowId(fromRecordName name: String) -> UUID? {
        guard name.hasPrefix(prompterRecordNamePrefix) else { return nil }
        return UUID(uuidString: String(name.dropFirst(prompterRecordNamePrefix.count)))
    }
}
