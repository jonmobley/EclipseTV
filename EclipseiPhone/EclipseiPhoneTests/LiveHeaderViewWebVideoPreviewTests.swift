//
//  LiveHeaderViewWebVideoPreviewTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Testing
import UIKit
@testable import EclipseiPhone

/// With nothing connected the hero plays a live YouTube / Vimeo link itself.
@MainActor
struct LiveHeaderViewWebVideoPreviewTests {

    private let link = WebVideoLink.youTube(id: "dQw4w9WgXcQ", startAt: 0)

    @Test func showingALinkPutsAPlayerInTheHero() {
        let header = makeHeader()
        #expect(!header.isWebVideoPreviewActive)

        header.showWebVideoPreview(link)
        #expect(header.isWebVideoPreviewActive)
        #expect(header.webVideoHost?.superview === header)
        // The embed takes no touches; the hero's transport drives it.
        #expect(header.webVideoView?.isUserInteractionEnabled == false)
        header.clearWebVideoPreview()
    }

    @Test func aRefreshForTheSameLinkKeepsThePlayer() {
        let header = makeHeader()
        header.showWebVideoPreview(link)
        let first = header.webVideoView

        header.configureOverlay(
            title: "Video", systemImage: "play.rectangle.fill", fillColor: .black,
            keepHeroVideo: true, showsTransport: true
        )
        header.showWebVideoPreview(link)
        #expect(header.webVideoView === first)
        header.clearWebVideoPreview()
    }

    @Test func aDifferentLinkReplacesThePlayer() {
        let header = makeHeader()
        header.showWebVideoPreview(link)
        let first = header.webVideoView

        header.showWebVideoPreview(.vimeo(id: "76979871", hash: nil, startAt: 0))
        #expect(header.isWebVideoPreviewActive)
        #expect(header.webVideoView !== first)
        header.clearWebVideoPreview()
    }

    @Test func movingOnFromVideoRemovesThePlayer() {
        let header = makeHeader()
        header.showWebVideoPreview(link)

        header.configureOverlay(
            title: "Background", systemImage: "seal.fill", fillColor: .black
        )
        #expect(!header.isWebVideoPreviewActive)
        #expect(header.webVideoHost == nil)
    }

    @Test func transportDoesNothingWithoutAPlayer() {
        let header = makeHeader()
        #expect(!header.toggleWebVideoPlayback())
        #expect(!header.skipWebVideo(by: 10))
        #expect(!header.seekWebVideo(to: 30))
    }

    @Test func seekMovesTheScrubberWithinTheVideo() {
        let header = makeHeader()
        header.showWebVideoPreview(link)
        header.webVideoPreviewState = PlaybackState(isPlaying: true, currentTime: 10, duration: 60)

        #expect(header.skipWebVideo(by: 15))
        #expect(header.webVideoPreviewState.currentTime == 25)
        #expect(header.seekWebVideo(to: 500))
        #expect(header.webVideoPreviewState.currentTime == 60)
        header.clearWebVideoPreview()
    }

    @Test func directFilesAreNotEmbeds() {
        let header = makeHeader()
        header.showWebVideoPreview(.directFile(URL(string: "https://example.com/a.mp4")!))
        #expect(!header.isWebVideoPreviewActive)
    }

    private func makeHeader() -> LiveHeaderView {
        let header = LiveHeaderView()
        header.frame = CGRect(x: 0, y: 0, width: 390, height: 220)
        return header
    }
}
