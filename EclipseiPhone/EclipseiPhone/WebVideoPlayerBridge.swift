//
//  WebVideoPlayerBridge.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation
import WebKit

/// Bridges YouTube / Vimeo embed player events from the AirPlay WebView to native.
///
/// Modeled on `EclipseWebMediaSync`, but talks to the provider player object
/// (`window.__eclipseWebVideo`) instead of an HTML5 `<video>` element.
enum WebVideoPlayerBridge {

    static let messageName = "eclipseWebVideo"

    /// Configuration for any web view that shows a video shell.
    @MainActor
    static func makeConfiguration(
        handler: WKScriptMessageHandler
    ) -> WKWebViewConfiguration {
        let config = EclipseWebKit.makeConfiguration()
        config.userContentController.add(
            WeakScriptMessageHandler(delegate: handler), name: messageName
        )
        config.userContentController.addUserScript(WKUserScript(
            source: WebVideoShellHTML.hidePlayerChromeJavaScript,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: false
        ))
        return config
    }

    /// Play / pause / seek payload posted by the shell's reporter.
    struct Event: Equatable {
        var action: String
        var currentTime: Double
        var duration: Double
        var paused: Bool
        var muted: Bool
        /// What to tell the operator when the player refused the video.
        var failure: WebVideoFailure?

        init?(messageBody: Any) {
            guard let dict = messageBody as? [String: Any] else { return nil }
            action = (dict["action"] as? String) ?? ""
            guard !action.isEmpty else { return nil }
            currentTime = dict["currentTime"] as? Double ?? 0
            duration = dict["duration"] as? Double ?? 0
            paused = dict["paused"] as? Bool ?? true
            muted = dict["muted"] as? Bool ?? false
            failure = action == "error"
                ? WebVideoFailure(code: dict["code"] as? Int ?? 0) : nil
        }

        /// Announces a refused video so the phone can say why nothing is playing.
        func reportFailureIfNeeded() {
            guard let failure else { return }
            NotificationCenter.default.post(
                name: WebVideoFailure.didFailNotification,
                object: nil,
                userInfo: [WebVideoFailure.messageKey: failure.message]
            )
        }

        /// Snapshot for the phone hero scrubber.
        var playbackState: PlaybackState {
            PlaybackState(
                itemId: nil,
                isPlaying: !paused && action != "ended" && action != "error",
                currentTime: currentTime.isFinite ? max(0, currentTime) : 0,
                duration: duration.isFinite ? max(0, duration) : 0
            )
        }
    }

    /// JS that invokes `window.__eclipseWebVideo.play()`.
    static let playJavaScript = "window.__eclipseWebVideo && window.__eclipseWebVideo.play();"

    /// JS that invokes `window.__eclipseWebVideo.pause()`.
    static let pauseJavaScript = "window.__eclipseWebVideo && window.__eclipseWebVideo.pause();"

    /// JS that seeks the embed player to `seconds`.
    static func seekJavaScript(to seconds: TimeInterval) -> String {
        let t = seconds.isFinite ? max(0, seconds) : 0
        return "window.__eclipseWebVideo && window.__eclipseWebVideo.seek(\(t));"
    }

    /// JS that frames the video: fill crops to the panel, fit letterboxes.
    static func fillJavaScript(_ fill: Bool) -> String {
        "document.body.classList.toggle('fill', \(fill));"
    }

    /// JS that mutes or unmutes the embed player.
    static func muteJavaScript(_ muted: Bool) -> String {
        "window.__eclipseWebVideo && window.__eclipseWebVideo.mute(\(muted ? "true" : "false"));"
    }
}

/// Why a YouTube / Vimeo player refused to play, from the shell's error code.
enum WebVideoFailure: Equatable {
    case invalidLink
    case unavailable
    case embeddingDisabled
    case offline
    case blocked

    static let didFailNotification = Notification.Name("WebVideoFailure.didFail")
    static let messageKey = "message"

    /// YouTube's IFrame API codes; `-1` is the shell's own "player never loaded".
    init(code: Int) {
        switch code {
        case -1: self = .offline
        case 2: self = .invalidLink
        case 100: self = .unavailable
        case 101, 150: self = .embeddingDisabled
        default: self = .blocked
        }
    }

    /// Plain words for the phone's toast.
    var message: String {
        switch self {
        case .invalidLink: return "This video link isn't valid."
        case .unavailable: return "This video is private or was removed."
        case .embeddingDisabled:
            return "This video's owner doesn't allow it to play in other apps."
        case .offline: return "Can't load the video player. Check your internet connection."
        case .blocked: return "The video site wouldn't play this video."
        }
    }
}
