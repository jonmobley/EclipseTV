//
//  LiveHeaderView+WebVideoPreview.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit
import WebKit

// MARK: - In-Hero YouTube / Vimeo Video (phone-only live)

/// With nothing connected (Practice Mode) the hero is the output, so a live
/// YouTube / Vimeo card plays here: the same bare embed shell the AirPlay screen
/// loads (`WebVideoShellHTML`), driven by the hero's own transport.
///
/// Direct media links (`.mp4`, `.m3u8`, …) do not come here; they play in the
/// hero's `AVPlayer` through `showLibraryVideoPreview`.
extension LiveHeaderView: WKScriptMessageHandler {

    /// True while the phone hero owns YouTube / Vimeo playback.
    var isWebVideoPreviewActive: Bool { webVideoView != nil }

    /// Plays a YouTube / Vimeo link in the hero when there is no external display.
    ///
    /// Keeps the same player across `refreshLiveHeader` when `link` matches.
    func showWebVideoPreview(_ link: WebVideoLink) {
        if webVideoPreviewLink == link, webVideoView != nil {
            setStaticPreviewHidden(true)
            bringWebVideoChromeToFront()
            return
        }

        // Also drops any earlier embed.
        clearLibraryVideoPreview()
        clearWebPreview(parking: true)
        clearPDFPreview()
        clearScreensaverPreview()
        clearCameraPreview()

        guard let html = WebVideoShellHTML.document(for: link),
              let base = link.shellBaseURL else { return }

        let host = UIView()
        host.backgroundColor = .black
        host.clipsToBounds = true
        host.translatesAutoresizingMaskIntoConstraints = false
        insertSubview(host, at: 0)
        NSLayoutConstraint.activate([
            host.topAnchor.constraint(equalTo: topAnchor),
            host.bottomAnchor.constraint(equalTo: bottomAnchor),
            host.leadingAnchor.constraint(equalTo: leadingAnchor),
            host.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        webVideoHost = host

        let config = EclipseWebKit.makeConfiguration()
        config.userContentController.add(
            WeakScriptMessageHandler(delegate: self),
            name: WebVideoPlayerBridge.messageName
        )
        let view = WKWebView(frame: host.bounds, configuration: config)
        EclipseWebKit.applyDesktopSite(to: view)
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.scrollView.showsVerticalScrollIndicator = false
        view.scrollView.showsHorizontalScrollIndicator = false
        view.scrollView.bounces = false
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.isOpaque = true
        view.backgroundColor = .black
        view.scrollView.backgroundColor = .black
        // The hero's transport drives the player; the embed takes no touches, so
        // it can never wander off to another video or to the provider's site.
        view.isUserInteractionEnabled = false
        host.addSubview(view)
        webVideoView = view
        webVideoPreviewLink = link
        webVideoPreviewState = PlaybackState()

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleWebVideoTap))
        host.addGestureRecognizer(tap)

        PresentationAudioSession.activateIfNeeded(muted: false)
        view.loadHTMLString(html, baseURL: base)

        setStaticPreviewHidden(true)
        bringWebVideoChromeToFront()
        updatePlayback(webVideoPreviewState)
    }

    /// Stops and removes the in-hero embed.
    func clearWebVideoPreview() {
        guard webVideoHost != nil || webVideoView != nil else { return }
        if let view = webVideoView {
            view.configuration.userContentController.removeScriptMessageHandler(
                forName: WebVideoPlayerBridge.messageName
            )
            // Silence it now; the page itself goes when the view is released.
            view.evaluateJavaScript(WebVideoPlayerBridge.pauseJavaScript, completionHandler: nil)
            view.stopLoading()
            view.removeFromSuperview()
        }
        webVideoView = nil
        webVideoPreviewLink = nil
        webVideoPreviewState = PlaybackState()
        webVideoHost?.removeFromSuperview()
        webVideoHost = nil
        resetTransportChrome()
        setStaticPreviewHidden(false)
    }

    /// Play / pause the in-hero embed. False when the hero is not playing one.
    @discardableResult
    func toggleWebVideoPlayback() -> Bool {
        guard let view = webVideoView else { return false }
        if webVideoPreviewState.isPlaying {
            view.evaluateJavaScript(WebVideoPlayerBridge.pauseJavaScript, completionHandler: nil)
            return true
        }
        PresentationAudioSession.activateIfNeeded(muted: false)
        // Both players restart from the top when asked to play a finished video.
        view.evaluateJavaScript(WebVideoPlayerBridge.playJavaScript, completionHandler: nil)
        return true
    }

    /// Relative skip on the in-hero embed.
    @discardableResult
    func skipWebVideo(by delta: TimeInterval) -> Bool {
        guard webVideoView != nil else { return false }
        return seekWebVideo(to: webVideoPreviewState.currentTime + delta)
    }

    /// Absolute seek on the in-hero embed.
    @discardableResult
    func seekWebVideo(to position: TimeInterval) -> Bool {
        guard let view = webVideoView else { return false }
        let target = AirPlayVideoTransport.clampedTime(
            position, duration: webVideoPreviewState.duration
        )
        view.evaluateJavaScript(
            WebVideoPlayerBridge.seekJavaScript(to: target), completionHandler: nil
        )
        // Move the scrubber now; the player's next report confirms it.
        webVideoPreviewState.currentTime = target
        updatePlayback(webVideoPreviewState)
        return true
    }

    // MARK: - WKScriptMessageHandler

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard webVideoView != nil,
              message.name == WebVideoPlayerBridge.messageName,
              let event = WebVideoPlayerBridge.Event(messageBody: message.body)
        else { return }

        webVideoPreviewState = event.playbackState
        if event.action == "play" || (event.action == "timeupdate" && !event.paused) {
            PresentationAudioSession.activateIfNeeded(muted: event.muted)
            AudioAmbientPolicy.applyYieldIfNeeded(
                forWebVideoPlaying: !event.paused, muted: event.muted
            )
        }
        updatePlayback(webVideoPreviewState)
        noteLibraryVideoPlaybackForTransport(isPlaying: webVideoPreviewState.isPlaying)
    }

    // MARK: - Private

    private func bringWebVideoChromeToFront() {
        if let host = webVideoHost {
            insertSubview(host, at: 0)
        }
        bringWebPreviewChromeToFront()
        bringExpandControlToFront()
    }

    /// Like a video player: a tap shows or tucks the transport; play / pause is
    /// the button's job.
    @objc private func handleWebVideoTap() {
        guard !isCompactPresentation else { return }
        toggleTransportChrome()
    }
}
