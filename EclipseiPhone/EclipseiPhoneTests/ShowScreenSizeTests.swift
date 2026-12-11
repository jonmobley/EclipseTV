//
//  ShowScreenSizeTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import CloudKit
import Foundation
import Testing
import UIKit
@testable import EclipseiPhone

/// Screen Size is per Show: saved on the Show, synced, and offered by New Show.
/// Pure rules only; nothing here writes the global output settings.
@MainActor
struct ShowScreenSizeTests {

    private let wall = ShowScreenSize(width: 2048, height: 768)

    // MARK: - Model

    @Test func rejectsSizesTooSmallToBeAScreen() {
        #expect(ShowScreenSize(width: 1, height: 1080) == nil)
        #expect(ShowScreenSize(width: 2048, height: 768)?.sizeLabel == "2048×768")
    }

    @Test func olderSavedShowsAreStandard() throws {
        let album = LocalAlbum(name: "Legacy", screenSize: wall)
        var object = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(album)) as? [String: Any]
        )
        object.removeValue(forKey: "screenSize")
        let data = try JSONSerialization.data(withJSONObject: object)
        #expect(try JSONDecoder().decode(LocalAlbum.self, from: data).screenSize == nil)
    }

    @Test func savedShowKeepsItsSize() throws {
        let album = LocalAlbum(name: "Wall", screenSize: wall)
        let decoded = try JSONDecoder().decode(LocalAlbum.self, from: JSONEncoder().encode(album))
        #expect(decoded.screenSize == wall)
    }

    @Test func storeSavesTheSizeAndNewShowsCanStartWithOne() throws {
        let suite = "ShowScreenSize.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = LocalAlbumStore(defaults: defaults)
        let plain = try store.create(name: "Stage", orientation: .landscape)
        #expect(plain.screenSize == nil)
        store.setScreenSize(wall, albumId: plain.id)
        #expect(store.album(id: plain.id)?.screenSize == wall)
        let sized = try store.create(name: "Wall", orientation: .landscape, screenSize: wall)
        #expect(sized.screenSize == wall)
        // Custom sizes are Landscape only, so a Vertical Show never stores one.
        let tall = try store.create(name: "Tall", orientation: .portrait, screenSize: wall)
        #expect(tall.screenSize == nil)
    }

    // MARK: - iCloud record

    @Test func sizeSyncsWithTheShowRecord() throws {
        let album = LocalAlbum(name: "Wall", screenSize: wall)
        let record = CloudKitRecordMapper.makeShowRecord(from: album)
        #expect(record[CloudKitSchema.ShowKey.screenWidth] as? Int == 2048)
        #expect(record[CloudKitSchema.ShowKey.screenHeight] as? Int == 768)
        #expect(try #require(CloudKitRecordMapper.album(from: record)).screenSize == wall)
    }

    @Test func standardShowWritesNoSizeFields() throws {
        let record = CloudKitRecordMapper.makeShowRecord(from: LocalAlbum(name: "Plain"))
        #expect(record[CloudKitSchema.ShowKey.screenWidth] == nil)
        #expect(record[CloudKitSchema.ShowKey.screenHeight] == nil)
        #expect(try #require(CloudKitRecordMapper.album(from: record)).screenSize == nil)
    }

    @Test func backToStandardClearsTheRecordFields() throws {
        let sized = LocalAlbum(name: "Wall", screenSize: wall)
        let record = CloudKitRecordMapper.makeShowRecord(from: sized)
        var plain = sized
        plain.screenSize = nil
        let updated = CloudKitRecordMapper.makeShowRecord(from: plain, existing: record)
        #expect(updated[CloudKitSchema.ShowKey.screenWidth] == nil)
        #expect(try #require(CloudKitRecordMapper.album(from: updated)).screenSize == nil)
    }

    @Test func newerDeviceWinsTheSize() throws {
        let id = UUID()
        let local = LocalAlbum(id: id, name: "Wall", screenSize: wall)
        let remote = LocalAlbum(id: id, name: "Wall", screenSize: nil)
        let old = Date(timeIntervalSince1970: 100)
        let new = Date(timeIntervalSince1970: 200)
        #expect(CloudKitConflictResolver.mergeShows(
            local: local, localModified: old, remote: remote, remoteModified: new
        ).screenSize == nil)
        #expect(CloudKitConflictResolver.mergeShows(
            local: local, localModified: new, remote: remote, remoteModified: old
        ).screenSize == wall)
    }

    // MARK: - Applying a Show's size

    @Test func openingAShowChangesTheOutputOnlyWhenItDiffers() throws {
        let size = try #require(wall)
        let saved = ExternalOutputCustomSize(name: "Wall", width: 2048, height: 768)
        let other = ExternalOutputCustomSize(name: "Other", width: 512, height: 786)
        // Standard Show while a custom size is active: back to full screen.
        #expect(ExternalOutputSettings.screenSizeChange(
            showSize: nil, showOrientation: .landscape, active: saved
        ) == .some(nil))
        // Custom Show while full screen, or another size, is active: take the Show's.
        #expect(ExternalOutputSettings.screenSizeChange(
            showSize: size, showOrientation: .landscape, active: nil
        ) == .some(size))
        #expect(ExternalOutputSettings.screenSizeChange(
            showSize: size, showOrientation: .landscape, active: other
        ) == .some(size))
        // Already right: nothing to do (no settings notice is posted).
        #expect(ExternalOutputSettings.screenSizeChange(
            showSize: size, showOrientation: .landscape, active: saved
        ) == .none)
        #expect(ExternalOutputSettings.screenSizeChange(
            showSize: nil, showOrientation: .landscape, active: nil
        ) == .none)
        // Vertical Shows never touch it: custom sizes are inactive there.
        #expect(ExternalOutputSettings.screenSizeChange(
            showSize: nil, showOrientation: .portrait, active: saved
        ) == .none)
    }

    // MARK: - New Show

    @Test func newShowOffersStandardFirstThenVerticalThenSizes() throws {
        let size = try #require(wall)
        let typed = try #require(ShowScreenSize(width: 512, height: 786))
        let saved = [
            ExternalOutputCustomSize(name: "Wall", width: 2048, height: 768),
            ExternalOutputCustomSize(name: "Same wall", width: 2048, height: 768)
        ]
        #expect(NewShowDisplayChoice.choices(saved: [], pending: nil) == [.standard, .vertical])
        #expect(NewShowDisplayChoice.choices(saved: saved, pending: typed)
            == [.standard, .vertical, .custom(size), .custom(typed)])
        // A typed size that is already saved is not listed twice.
        #expect(NewShowDisplayChoice.choices(saved: saved, pending: size)
            == [.standard, .vertical, .custom(size)])
    }

    @Test func displayChoiceSetsOrientationAndSize() throws {
        let size = try #require(wall)
        #expect(NewShowDisplayChoice.standard.orientation == .landscape)
        #expect(NewShowDisplayChoice.standard.screenSize == nil)
        #expect(NewShowDisplayChoice.vertical.orientation == .portrait)
        #expect(NewShowDisplayChoice.vertical.screenSize == nil)
        #expect(NewShowDisplayChoice.custom(size).orientation == .landscape)
        #expect(NewShowDisplayChoice.custom(size).screenSize == size)
    }

    @Test func newShowSheetStartsOnStandardWithCreateOff() {
        let sheet = NewShowViewController { _, _ in }
        sheet.loadViewIfNeeded()
        #expect(sheet.title == "New Show")
        #expect(sheet.navigationItem.rightBarButtonItem?.isEnabled == false)
        let standard = sheet.tableView(
            sheet.tableView, cellForRowAt: IndexPath(row: 0, section: 1)
        )
        #expect((standard.contentConfiguration as? UIListContentConfiguration)?.text
            == "Standard (16:9)")
        #expect(standard.accessoryType == .checkmark)
    }
}
