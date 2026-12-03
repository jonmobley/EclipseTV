//
//  CloudKitRecordMapper+CardNotes.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import CloudKit
import Foundation

// MARK: - Presenter notes on card records

/// Website, PDF, slideshow, countdown and poll cards carry their presenter note in
/// a `note` field (see `CloudKitSchema.CardKey`), exactly like a photo or video.
/// The record name is the card's UUID string, which is also its `MediaNoteStore` key.
extension CloudKitRecordMapper {

    /// Writes the card's note onto `record`: the text, or `""` when the user
    /// deleted it. Leaves the field alone when this device never had a note, and
    /// never sets it on a record riding with a shared Show (it has a `parent`).
    @discardableResult
    static func withCardNote(_ record: CKRecord?) -> CKRecord? {
        guard let record,
              CloudKitSchema.cardNoteRecordTypes.contains(record.recordType)
        else { return record }
        if record.parent != nil {
            record[CloudKitSchema.CardKey.note] = nil
        } else if let note = MediaNoteStore.cloudValue(forId: record.recordID.recordName) {
            record[CloudKitSchema.CardKey.note] = note as CKRecordValue
        }
        return record
    }

    /// Takes the note from a fetched card record into `MediaNoteStore` (`""`
    /// removes it). Only this user's own unshared records count, a record without
    /// the field leaves the local note alone, and a note edited here but not yet
    /// sent wins.
    static func applyRemoteCardNote(
        from record: CKRecord,
        hasPendingLocalEdits: Bool = false
    ) {
        guard CloudKitSchema.cardNoteRecordTypes.contains(record.recordType),
              !hasPendingLocalEdits,
              isPrivateToMe(record),
              let note = record[CloudKitSchema.CardKey.note] as? String
        else { return }
        MediaNoteStore.applyRemote(note, forId: record.recordID.recordName)
    }
}
