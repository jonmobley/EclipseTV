//
//  CloudKitCardNotesTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import CloudKit
import Foundation
import Testing
@testable import EclipseiPhone

/// Website, PDF, slideshow, countdown and poll cards carry their presenter note in a
/// `note` field: written when set or deleted, never on a shared Show's records, and
/// read only from this user's own unshared record.
@Suite(.serialized)
@MainActor
struct CloudKitCardNotesTests {

    private let noteKey = CloudKitSchema.CardKey.note

    // MARK: Write

    @Test func webPageWritesItsNote() {
        let page = WebPage(title: "Site", url: URL(string: "https://a.example")!)
        defer { MediaNoteStore.clear(forId: page.id.uuidString) }
        MediaNoteStore.setNote("  Open with the pricing  ", forId: page.id.uuidString)

        let record = write(page)
        #expect(record[noteKey] as? String == "Open with the pricing")
    }

    @Test func countdownWritesItsNote() {
        let item = ShowCountdown(showId: UUID(), name: "Break", duration: 60)
        defer { MediaNoteStore.clear(forId: item.id.uuidString) }
        MediaNoteStore.setNote("Lunch at noon", forId: item.id.uuidString)

        let record = CloudKitRecordMapper.makeCountdownRecord(from: item)
        CloudKitRecordMapper.withCardNote(record)
        #expect(record[noteKey] as? String == "Lunch at noon")
    }

    @Test func cardThatNeverHadANoteWritesNoField() {
        let page = WebPage(title: "Site", url: URL(string: "https://a.example")!)
        #expect(write(page)[noteKey] == nil)
    }

    @Test func deletedNoteWritesAnEmptyString() {
        let page = WebPage(title: "Site", url: URL(string: "https://a.example")!)
        let id = page.id.uuidString
        defer { MediaNoteStore.clear(forId: id) }
        MediaNoteStore.setNote("Old", forId: id)
        MediaNoteStore.setNote("", forId: id)

        #expect(write(page)[noteKey] as? String == "")
    }

    @Test func sharedShowRecordsNeverCarryANote() {
        let page = WebPage(title: "Site", url: URL(string: "https://a.example")!)
        defer { MediaNoteStore.clear(forId: page.id.uuidString) }
        MediaNoteStore.setNote("Mine only", forId: page.id.uuidString)
        let record = CloudKitRecordMapper.makeWebPageRecord(from: page)
        record[noteKey] = "stale" as CKRecordValue
        record.parent = CKRecord.Reference(
            recordID: CKRecord.ID(recordName: UUID().uuidString, zoneID: CloudKitSchema.zoneID),
            action: .none
        )

        CloudKitRecordMapper.withCardNote(record)
        #expect(record[noteKey] == nil)
    }

    @Test func prompterRecordsAreLeftAlone() {
        let id = UUID().uuidString
        defer { MediaNoteStore.clear(forId: id) }
        MediaNoteStore.setNote("Script note", forId: id)
        let record = CKRecord(
            recordType: CloudKitSchema.RecordType.prompter,
            recordID: CKRecord.ID(recordName: id)
        )
        CloudKitRecordMapper.withCardNote(record)
        #expect(record[noteKey] == nil)
    }

    // MARK: Read

    @Test func fetchedNoteReachesTheStoreAndEmptyDeletesIt() {
        let page = WebPage(title: "Site", url: URL(string: "https://a.example")!)
        let id = page.id.uuidString
        defer { MediaNoteStore.clear(forId: id) }

        let incoming = write(page)
        incoming[noteKey] = "From the Mac" as CKRecordValue
        CloudKitRecordMapper.applyRemoteCardNote(from: incoming)
        #expect(MediaNoteStore.note(forId: id) == "From the Mac")
        // Arriving from iCloud must not look like a local delete to send back.
        #expect(MediaNoteStore.cloudValue(forId: id) == "From the Mac")

        incoming[noteKey] = "" as CKRecordValue
        CloudKitRecordMapper.applyRemoteCardNote(from: incoming)
        #expect(MediaNoteStore.note(forId: id) == nil)
    }

    @Test func recordWithoutANoteLeavesTheLocalNote() {
        let page = WebPage(title: "Site", url: URL(string: "https://a.example")!)
        let id = page.id.uuidString
        defer { MediaNoteStore.clear(forId: id) }
        MediaNoteStore.setNote("Mine", forId: id)

        CloudKitRecordMapper.applyRemoteCardNote(from: write(page))
        #expect(MediaNoteStore.note(forId: id) == "Mine")
    }

    @Test func pendingLocalNoteSurvivesAnOlderFetchedRecord() {
        let page = WebPage(title: "Site", url: URL(string: "https://a.example")!)
        let id = page.id.uuidString
        defer { MediaNoteStore.clear(forId: id) }
        MediaNoteStore.setNote("Mine", forId: id)
        let incoming = write(page)
        incoming[noteKey] = "Older" as CKRecordValue

        CloudKitRecordMapper.applyRemoteCardNote(from: incoming, hasPendingLocalEdits: true)
        #expect(MediaNoteStore.note(forId: id) == "Mine")
    }

    @Test func sharedOrParentedRecordsAreNotRead() {
        let page = WebPage(title: "Site", url: URL(string: "https://a.example")!)
        let id = page.id.uuidString
        defer { MediaNoteStore.clear(forId: id) }

        let parented = write(page)
        parented[noteKey] = "Theirs" as CKRecordValue
        parented.parent = CKRecord.Reference(
            recordID: CKRecord.ID(recordName: UUID().uuidString, zoneID: CloudKitSchema.zoneID),
            action: .none
        )
        CloudKitRecordMapper.applyRemoteCardNote(from: parented)
        #expect(MediaNoteStore.note(forId: id) == nil)

        let foreignZone = CKRecordZone.ID(zoneName: "z", ownerName: "_someoneElse")
        let foreign = CKRecord(
            recordType: CloudKitSchema.RecordType.webPage,
            recordID: CKRecord.ID(recordName: id, zoneID: foreignZone)
        )
        foreign[noteKey] = "Theirs" as CKRecordValue
        CloudKitRecordMapper.applyRemoteCardNote(from: foreign)
        #expect(MediaNoteStore.note(forId: id) == nil)
    }

    // MARK: Helpers

    private func write(_ page: WebPage) -> CKRecord {
        let record = CloudKitRecordMapper.makeWebPageRecord(from: page)
        CloudKitRecordMapper.withCardNote(record)
        return record
    }
}
