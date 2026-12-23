//
//  WebVideoPlaybackTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Testing
import UIKit
import WebKit
@testable import EclipseiPhone

@MainActor
struct WebVideoPlaybackTests {

    private let link = WebVideoLink.youTube(id: "dQw4w9WgXcQ", startAt: 0)

    // MARK: - Identity and errors

    @Test func youTubeShellIdentifiesTheApp() throws {
        let host = try #require(link.shellBaseURL?.host)
        #expect(host != "www.youtube.com")
        #expect(host == Bundle.main.bundleIdentifier?.lowercased())
    }

    @Test func errorCodesBecomeFailures() {
        let cases: [(Int, WebVideoFailure)] = [
            (-1, .offline), (2, .invalidLink), (100, .unavailable),
            (101, .embeddingDisabled), (150, .embeddingDisabled), (153, .blocked)
        ]
        for (code, failure) in cases {
            let event = WebVideoPlayerBridge.Event(
                messageBody: ["action": "error", "code": code] as [String: Any]
            )
            #expect(event?.failure == failure)
            #expect(event?.playbackState.isPlaying == false)
        }
        let play = WebVideoPlayerBridge.Event(messageBody: ["action": "play"])
        #expect(play?.failure == nil)
    }

    // MARK: - Fit / Fill

    @Test func shellFitsUnlessAskedToFill() throws {
        let fit = try #require(WebVideoShellHTML.document(for: link))
        let fill = try #require(WebVideoShellHTML.document(for: link, fill: true))
        #expect(fit.contains("<body class=\"\">"))
        #expect(fill.contains("<body class=\"fill\">"))
    }

    // MARK: - Player chrome

    /// The script must reach YouTube's own frame, which is not the main one.
    @Test func videoWebViewsHideYouTubesOwnControlsInEveryFrame() throws {
        let player = try #require(WebVideoHeroPlayer(link: link, fill: false))
        let scripts = player.webView.configuration.userContentController.userScripts
        let hide = try #require(scripts.first {
            $0.source == WebVideoShellHTML.hidePlayerChromeJavaScript
        })
        #expect(!hide.isForMainFrameOnly)
    }

    // MARK: - Hero

    @Test func heroPlaysEmbedAndDropsItForOtherContent() {
        let header = LiveHeaderView(frame: CGRect(x: 0, y: 0, width: 390, height: 146))
        header.showWebVideoPreview(link: link, itemId: "page")
        let player = header.webVideoPlayer
        #expect(player != nil)
        #expect(header.isLibraryVideoPreviewActive)

        // A refresh keeps the same player, so the video doesn't restart.
        header.configureOverlay(
            title: "Video", systemImage: nil, fillColor: .black, keepVideoPreview: true
        )
        header.showWebVideoPreview(link: link, itemId: "page")
        #expect(header.webVideoPlayer === player)
        #expect(header.toggleLibraryVideoPlayback())
        #expect(header.seekLibraryVideo(to: 12))
        #expect(header.libraryVideoPlaybackState.currentTime == 12)

        header.configureOverlay(title: "Camera", systemImage: nil, fillColor: .black)
        #expect(header.webVideoPlayer == nil)
        #expect(!header.isLibraryVideoPreviewActive)
    }
}
