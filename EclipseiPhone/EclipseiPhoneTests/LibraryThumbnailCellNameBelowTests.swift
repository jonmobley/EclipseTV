//
//  LibraryThumbnailCellNameBelowTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Testing
import UIKit
@testable import EclipseiPhone

/// Names under the picture survive a tile redrawing its caption twice
/// (the Camera tile did, and lost its name, 2026-11-30).
@MainActor
struct LibraryThumbnailCellNameBelowTests {

    private func cell() -> LibraryThumbnailCell {
        let cell = LibraryThumbnailCell(frame: CGRect(x: 0, y: 0, width: 160, height: 114))
        cell.namesBelow = true
        return cell
    }

    @Test func secondPassKeepsMovedName() {
        let cell = cell()
        cell.captionLabel.text = "Camera"
        cell.captionLabel.isHidden = false
        cell.updateCaptionScrim()
        cell.updateCaptionScrim()
        #expect(cell.nameLabel.text == "Camera")
        #expect(cell.nameLabel.isHidden == false)
        #expect(cell.captionLabel.isHidden == true)
    }

    @Test func cameraTileShowsItsName() {
        let cell = cell()
        cell.configureCamera(isLive: false, lastFrame: nil, warmPreview: false)
        cell.updateCaptionScrim()
        #expect(cell.nameLabel.text == "Camera")
        #expect(cell.nameLabel.isHidden == false)
    }

    @Test func hiddenCardTitlesHideTheName() {
        let cell = cell()
        cell.captionLabel.text = "Camera"
        cell.captionLabel.isHidden = false
        cell.updateCaptionScrim()
        cell.hidesCaptions = true
        cell.updateCaptionScrim()
        #expect(cell.nameLabel.isHidden == true)
    }

    @Test func clearedCaptionClearsTheName() {
        let cell = cell()
        cell.captionLabel.text = "Camera"
        cell.captionLabel.isHidden = false
        cell.updateCaptionScrim()
        cell.captionLabel.text = nil
        cell.updateCaptionScrim()
        #expect(cell.nameLabel.isHidden == true)
    }
}
