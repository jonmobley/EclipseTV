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
///
/// These never start a real embed: a suite that loaded the YouTube player and
/// switched on audio stalled the whole parallel CI test process for minutes and
/// made timing tests in other suites fail (2026-12-11).
@MainActor
struct LiveHeaderViewWebVideoPreviewTests {

    @Test func transportDoesNothingWithoutAPlayer() {
        let header = makeHeader()
        #expect(!header.isWebVideoPreviewActive)
        #expect(!header.toggleWebVideoPlayback())
        #expect(!header.skipWebVideo(by: 10))
        #expect(!header.seekWebVideo(to: 30))
    }

    @Test func directFilesAreNotEmbeds() {
        let header = makeHeader()
        header.showWebVideoPreview(.directFile(URL(string: "https://example.com/a.mp4")!))
        #expect(!header.isWebVideoPreviewActive)
        #expect(header.webVideoHost == nil)
    }

    @Test func aHeroWithoutAVideoPlayerNeverHidesItsTransport() {
        let header = makeHeader()
        #expect(!header.transportAutoHides)
        #expect(!header.isHeroPlayerPlaying)
    }

    private func makeHeader() -> LiveHeaderView {
        let header = LiveHeaderView()
        header.frame = CGRect(x: 0, y: 0, width: 390, height: 220)
        return header
    }
}
