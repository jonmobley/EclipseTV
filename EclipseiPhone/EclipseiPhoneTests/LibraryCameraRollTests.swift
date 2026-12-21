//
//  LibraryCameraRollTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Testing
import UIKit
@testable import EclipseiPhone

@Suite(.serialized)
@MainActor
struct LibraryCameraRollTests {

    // MARK: - Rule

    @Test func keepsOnlyCapturesNewestFirst() {
        let imported = item("imported.jpg")
        let old = item("old.jpg")
        let new = item("new.mov", isVideo: true)
        let dates = [
            old.id: Date(timeIntervalSince1970: 100),
            new.id: Date(timeIntervalSince1970: 200)
        ]
        let roll = LibraryCameraRoll.items(in: [old, imported, new], captureDates: dates)
        #expect(roll.map(\.id) == [new.id, old.id])
    }

    @Test func capturesTakenAtTheSameInstantKeepLibraryOrder() {
        let first = item("a.jpg")
        let second = item("b.jpg")
        let same = Date(timeIntervalSince1970: 50)
        let roll = LibraryCameraRoll.items(
            in: [first, second], captureDates: [second.id: same, first.id: same]
        )
        #expect(roll.map(\.id) == [first.id, second.id])
    }

    @Test func noCapturesGivesAnEmptyRoll() {
        #expect(LibraryCameraRoll.items(in: [item("a.jpg")], captureDates: [:]).isEmpty)
    }

    @Test func captureDatesAreKeyedByLibraryIdAndSkipDeletedCaptures() {
        let suite = "camera-roll-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = CaptureStore(defaults: defaults)
        let taken = Date(timeIntervalSince1970: 1_000)
        let kept = CaptureRecord(
            isVideo: false, capturedAt: taken, fileExtension: "jpg"
        )
        let removed = CaptureRecord(
            isVideo: true, fileExtension: "mov", isDeleted: true
        )
        store.upsert(kept)
        store.upsert(removed)

        let dates = LibraryCameraRoll.captureDates(from: store)
        #expect(dates[kept.libraryFileName] == taken)
        #expect(dates[removed.libraryFileName] == nil)
    }

    // MARK: - Library page

    @Test func cameraRollFilterShowsOnlyCaptures() {
        let picker = MediaLibraryPickerViewController()
        let imported = item("imported.jpg")
        let photo = item("capture.jpg")
        let movie = item("capture.mov", isVideo: true)
        picker.captureDates = [
            photo.id: Date(timeIntervalSince1970: 10),
            movie.id: Date(timeIntervalSince1970: 20)
        ]
        picker.filter = .cameraRoll
        let items = picker.displayedItems(
            from: [imported, photo, movie], pdfs: [SavedPDF(title: "Bulletin")]
        )
        #expect(items == [.media(movie.id), .media(photo.id)])
    }

    @Test func capturesStayUnderAllImageAndVideo() {
        let picker = MediaLibraryPickerViewController()
        let imported = item("imported.jpg")
        let photo = item("capture.jpg")
        let movie = item("capture.mov", isVideo: true)
        picker.captureDates = [photo.id: Date(), movie.id: Date()]
        let media = [imported, photo, movie]

        picker.filter = .all
        #expect(picker.displayedItems(from: media, pdfs: []).count == 3)
        picker.filter = .image
        #expect(picker.displayedItems(from: media, pdfs: []).contains(.media(photo.id)))
        picker.filter = .video
        #expect(picker.displayedItems(from: media, pdfs: []) == [.media(movie.id)])
    }

    @Test func emptyCameraRollSaysWhereCapturesComeFrom() {
        let picker = MediaLibraryPickerViewController()
        picker.filter = .cameraRoll
        #expect(picker.emptyMessage().contains("take with the camera"))
    }

    // MARK: - Tile mark

    @Test func markShowsIsSpokenAndClearsOnReuse() {
        let cell = LibraryThumbnailCell(frame: CGRect(x: 0, y: 0, width: 160, height: 120))
        let capture = item("capture.jpg")
        cell.configure(with: capture, thumbnail: nil, isLive: false)
        #expect(!cell.isShowingCameraRollMark)

        cell.setCameraRollMark(true)
        #expect(cell.isShowingCameraRollMark)
        #expect(cell.accessibilityLabel?.contains("Camera Roll") == true)

        // The same tile handed to an imported photo must not keep the mark.
        cell.configure(with: item("imported.jpg"), thumbnail: nil, isLive: false)
        #expect(!cell.isShowingCameraRollMark)
    }

    private func item(_ name: String, isVideo: Bool = false) -> LibraryItemDTO {
        LibraryItemDTO(
            id: "camera-roll-\(UUID().uuidString)-\(name)", name: name, isVideo: isVideo,
            duration: isVideo ? 12 : 0, isAvailable: true
        )
    }
}
