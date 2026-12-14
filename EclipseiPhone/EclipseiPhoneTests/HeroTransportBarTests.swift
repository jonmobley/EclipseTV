//
//  HeroTransportBarTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Testing
import UIKit
@testable import EclipseiPhone

/// Phone-played hero video puts its transport in a row under the picture; a
/// TV-driven hero, or one too narrow for the row, keeps it on the picture.
@MainActor
struct HeroTransportBarTests {

    @Test func phonePlayedVideoMovesTheTransportOffThePicture() {
        let bar = PlaybackControlsView(style: .bar)
        let header = makeHeader(bar: bar)
        var reports = 0
        header.onDetachedTransportNeedChange = { reports += 1 }
        playOnPhone(header)

        #expect(header.wantsDetachedTransport)
        #expect(header.usesDetachedTransport)
        #expect(header.controls.isHidden)
        #expect(!header.transportAutoHides)
        #expect(reports == 1)

        // A tap on the picture has nothing to tuck.
        header.toggleTransportChrome()
        #expect(!header.isTransportChromeTucked)
        #expect(header.heroExpandButton?.alpha == 1)

        header.clearLibraryVideoPreview()
        #expect(!header.wantsDetachedTransport)
        #expect(reports == 2)
    }

    @Test func noRoomKeepsTheTransportOnThePicture() {
        let bar = PlaybackControlsView(style: .bar)
        let header = makeHeader(bar: bar)
        playOnPhone(header)
        header.detachedTransportHasRoom = false

        #expect(header.wantsDetachedTransport)
        #expect(!header.usesDetachedTransport)
        #expect(!header.controls.isHidden)
        header.clearLibraryVideoPreview()
    }

    /// AirPlay / Eclipse TV: the hero is a remote, so the transport stays on it.
    @Test func tvDrivenHeroKeepsTheTransportOnThePicture() {
        let bar = PlaybackControlsView(style: .bar)
        let header = makeHeader(bar: bar)
        header.wantsPlaybackControls = true
        header.applyCollapseChrome()

        #expect(!header.wantsDetachedTransport)
        #expect(!header.controls.isHidden)
    }

    @Test func rowSendsTheSameCommandsAsTheOnPictureTransport() {
        let bar = PlaybackControlsView(style: .bar)
        let header = makeHeader(bar: bar)
        var toggles = 0
        var skips: [Double] = []
        var seeks: [Double] = []
        header.onTogglePlayPause = { toggles += 1 }
        header.onSkip = { skips.append($0) }
        header.onSeek = { seeks.append($0) }

        bar.onTogglePlayPause?()
        bar.onSkip?(-10)
        bar.onSeek?(12)

        #expect(toggles == 1)
        #expect(skips == [-10])
        #expect(seeks == [12])
    }

    @Test func rowHeightFollowsHeroContentAndWidth() {
        typealias Grid = LibraryGridViewController
        let full = PlaybackControlsView.barHeight
        #expect(Grid.heroTransportBarHeight(showsLiveHero: true, wantsRow: true, fits: true) == full)
        #expect(Grid.heroTransportBarHeight(showsLiveHero: true, wantsRow: false, fits: true) == 0)
        #expect(Grid.heroTransportBarHeight(showsLiveHero: true, wantsRow: true, fits: false) == 0)
        #expect(Grid.heroTransportBarHeight(showsLiveHero: false, wantsRow: true, fits: true) == 0)

        // An upright phone's Landscape hero fits; a Vertical one does not.
        #expect(Grid.heroTransportBarFits(heroWidth: 358))
        #expect(!Grid.heroTransportBarFits(heroWidth: 200))
    }

    private func makeHeader(bar: PlaybackControlsView) -> LiveHeaderView {
        let header = LiveHeaderView(frame: CGRect(x: 0, y: 0, width: 320, height: 180))
        header.detachedTransport = bar
        return header
    }

    private func playOnPhone(_ header: LiveHeaderView) {
        header.wantsPlaybackControls = true
        header.showLibraryVideoPreview(
            url: URL(fileURLWithPath: "/nonexistent/hero-bar-test.mov"),
            itemId: "hero-bar-test",
            isMuted: true,
            isLooping: false,
            autoplay: false
        )
        header.applyCollapseChrome()
    }
}
