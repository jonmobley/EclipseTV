//
//  WebVideoHeroPlayer.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit
import WebKit

/// A YouTube / Vimeo embed playing in the phone hero, for when nothing is connected.
///
/// Runs the same shell page as the external display, so Fit / Fill, transport and
/// errors behave the same on both.
@MainActor
final class WebVideoHeroPlayer: NSObject, WKScriptMessageHandler {

    let link: WebVideoLink
    /// Non-interactive surface; the hero's own transport drives it.
    let webView: WKWebView
    private(set) var playbackState = PlaybackState()
    /// Called on every playback report from the page.
    var onPlaybackChange: (() -> Void)?

    /// - Returns: nil for direct files, which play in an `AVPlayer` instead.
    init?(link: WebVideoLink, fill: Bool) {
        guard let html = WebVideoShellHTML.document(for: link, fill: fill),
              let base = link.shellBaseURL else { return nil }
        self.link = link
        let config = EclipseWebKit.makeConfiguration()
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        config.userContentController.add(
            WeakScriptMessageHandler(delegate: self),
            name: WebVideoPlayerBridge.messageName
        )
        EclipseWebKit.applyDesktopSite(to: webView)
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.isOpaque = true
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black
        webView.isUserInteractionEnabled = false
        webView.loadHTMLString(html, baseURL: base)
    }

    func play() { run(WebVideoPlayerBridge.playJavaScript) }

    func pause() {
        playbackState.isPlaying = false
        run(WebVideoPlayerBridge.pauseJavaScript)
    }

    func seek(to position: TimeInterval) {
        let target = AirPlayVideoTransport.clampedTime(
            position, duration: playbackState.duration
        )
        playbackState.currentTime = target
        run(WebVideoPlayerBridge.seekJavaScript(to: target))
    }

    func setFill(_ fill: Bool) { run(WebVideoPlayerBridge.fillJavaScript(fill)) }

    /// Stops sound and playback for good.
    func tearDown() {
        onPlaybackChange = nil
        webView.configuration.userContentController
            .removeScriptMessageHandler(forName: WebVideoPlayerBridge.messageName)
        webView.stopLoading()
        webView.loadHTMLString("", baseURL: nil)
        webView.removeFromSuperview()
    }

    // MARK: - WKScriptMessageHandler

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard message.name == WebVideoPlayerBridge.messageName,
              let event = WebVideoPlayerBridge.Event(messageBody: message.body)
        else { return }
        playbackState = event.playbackState
        event.reportFailureIfNeeded()
        onPlaybackChange?()
    }

    private func run(_ javaScript: String) {
        webView.evaluateJavaScript(javaScript, completionHandler: nil)
    }
}
