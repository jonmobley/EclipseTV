//
//  MediaLibraryPickerSelectTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Testing
import UIKit
@testable import EclipseiPhone

@Suite(.serialized)
@MainActor
struct MediaLibraryPickerSelectTests {

    private func loadedPicker() -> MediaLibraryPickerViewController {
        let picker = MediaLibraryPickerViewController()
        picker.isHomeTabPage = true
        picker.loadViewIfNeeded()
        return picker
    }

    @Test func selectChecksItsOwnTileAndOffersActions() {
        let picker = loadedPicker()
        let item = MediaLibraryPickerViewController.Item.pdf(UUID())
        picker.items = [item]
        var reported: (Bool, UIMenu?)?
        picker.onSelectingChanged = { reported = ($0, $1) }

        picker.beginSelecting(seed: item)

        #expect(picker.isSelecting)
        #expect(picker.selected == [item])
        #expect(reported?.0 == true)
        #expect(reported?.1?.children.map(\.title) == ["Add to Show", "Delete"])

        picker.endSelecting()

        #expect(!picker.isSelecting)
        #expect(picker.selected.isEmpty)
        #expect(reported?.0 == false)
        #expect(reported?.1 == nil)
    }

    @Test func pickingForAShowHasNoSelectMode() {
        let picker = MediaLibraryPickerViewController()
        picker.targetShowId = UUID()
        picker.loadViewIfNeeded()

        picker.beginSelecting(seed: nil)

        #expect(!picker.isSelecting)
    }

    @Test func deleteWarningMentionsAppleTVOnlyForPhotosAndVideos() {
        let pdfOnly = MediaLibraryPickerViewController.selectionDeleteMessage(
            hasMedia: false, isLinked: true
        )
        let media = MediaLibraryPickerViewController.selectionDeleteMessage(
            hasMedia: true, isLinked: true
        )
        #expect(!pdfOnly.contains("Apple TV"))
        #expect(media.contains("Apple TV"))
    }
}
