//
//  ShowCardShapeTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//
//  A Show's cards take the output picture's shape (custom screen size or an
//  odd-shaped screen), and very wide shapes drop columns: one card per row on
//  a phone held upright, one fewer column on wider panes. Poll ribbon cues
//  stay 16:9 even in a Vertical show; slide ribbons keep the show's shape.
//

import Testing
import UIKit
@testable import EclipseiPhone

@MainActor
struct ShowCardShapeTests {

    private let inset: CGFloat = 16
    private let spacing: CGFloat = 12
    /// iPhone 16 Pro held upright.
    private let phoneWidth: CGFloat = 402
    /// 13-inch iPad held upright.
    private let iPadWidth: CGFloat = 1032

    @Test func landscapeCardsFollowTheOutputShape() {
        let wall = ShowCardShape.cardAspect(orientation: .landscape, outputAspect: 32.0 / 9.0)
        #expect(abs(wall - 32.0 / 9.0) < 0.001)
    }

    @Test func verticalCardsStayNineBySixteen() {
        let aspect = ShowCardShape.cardAspect(orientation: .portrait, outputAspect: 32.0 / 9.0)
        #expect(abs(aspect - 9.0 / 16.0) < 0.001)
    }

    @Test func standardShapeKeepsTheUsualColumns() {
        let columns = LibraryGridViewController.homeGridColumnCount(
            containerWidth: phoneWidth, sectionInset: inset, spacing: spacing,
            orientation: .landscape, cardAspect: 16.0 / 9.0
        )
        #expect(columns == 2)
    }

    @Test func slightlyWideShapeKeepsTwoColumnsOnAPhone() {
        let columns = LibraryGridViewController.homeGridColumnCount(
            containerWidth: phoneWidth, sectionInset: inset, spacing: spacing,
            orientation: .landscape, cardAspect: 21.0 / 9.0
        )
        #expect(columns == 2)
    }

    @Test func veryWideShapeIsOneColumnOnAPhone() {
        let tile = LibraryGridViewController.homeTileSize(
            containerWidth: phoneWidth, sectionInset: inset, spacing: spacing,
            orientation: .landscape, cardAspect: 32.0 / 9.0
        )
        #expect(tile.width == phoneWidth - inset * 2)
        #expect(abs(tile.height - (tile.width * 9 / 32).rounded(.down)) < 0.5)
    }

    @Test func veryWideShapeDropsOneColumnOnIPad() {
        let usual = LibraryGridViewController.homeGridColumnCount(
            containerWidth: iPadWidth, sectionInset: inset, spacing: spacing,
            orientation: .landscape
        )
        let wide = LibraryGridViewController.homeGridColumnCount(
            containerWidth: iPadWidth, sectionInset: inset, spacing: spacing,
            orientation: .landscape, cardAspect: 32.0 / 9.0
        )
        #expect(wide == usual - 1)
    }

    @Test func tallCustomShapePacksLikeVertical() {
        let columns = LibraryGridViewController.homeGridColumnCount(
            containerWidth: phoneWidth, sectionInset: inset, spacing: spacing,
            orientation: .landscape, cardAspect: 9.0 / 16.0
        )
        #expect(columns == 3)
    }

    @Test func pollRibbonTilesStaySixteenByNineInVertical() {
        let orientation = LibraryGridViewController.ribbonThumbOrientation(
            showsPollCues: true, displayMode: .portrait
        )
        let thumb = LibraryGridViewController.slideshowRibbonThumbSize(
            containerWidth: phoneWidth, sectionInset: inset, spacing: spacing,
            orientation: orientation
        )
        #expect(abs(thumb.width / thumb.height - 16.0 / 9.0) < 0.05)
    }

    @Test func slideRibbonTilesKeepTheShowsShape() {
        #expect(LibraryGridViewController.ribbonThumbOrientation(
            showsPollCues: false, displayMode: .portrait
        ) == .portrait)
    }

    @Test func columnsNeverDropBelowOne() {
        #expect(ShowCardShape.columns(1, cardAspect: 5, containerWidth: 900) == 1)
        #expect(ShowCardShape.columns(0, cardAspect: 1.5, containerWidth: 900) == 1)
    }
}
