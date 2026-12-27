//
//  TransitionDeadline.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation

/// Content the output has left but still shows until the next item is ready.
enum RetiredContent: Equatable {
    case web, webVideo, pdf, countdown, prompter
}

/// What to do when the next item on the external screen is slow. The rule: the
/// current picture stays until the next one can actually be seen, so a slow or
/// struggling phone never puts an empty screen in front of the audience.
enum TransitionDeadline {

    enum Decision: Equatable {
        case wait, reveal, keepPrevious
    }

    struct Progress: Equatable {
        var webDidCommit = false
        var webDidFinish = false
        var webLoaded = 0.0
        var videoItemReady = false
    }

    static let firstCheck: TimeInterval = 2.5
    static let recheck: TimeInterval = 0.5
    /// After this long the next item is treated as not coming.
    static let giveUp: TimeInterval = 30
    /// Longest the finished overlay covers the primary surface while it rebuilds.
    static let primaryCoverTimeout: TimeInterval = 10

    static func decide(
        for content: PresentationSource.Content,
        waited: TimeInterval,
        progress: Progress = Progress()
    ) -> Decision {
        let expired = waited >= giveUp
        switch content {
        case .image, .screensaver:
            return expired ? .keepPrevious : .wait
        case .video:
            // A loaded video whose layer never reports a frame is shown anyway.
            if progress.videoItemReady, waited >= 10 { return .reveal }
            return expired ? .keepPrevious : .wait
        case .web:
            // Some pages never finish loading but are readable long before.
            if progress.webDidCommit, progress.webLoaded >= 0.5 || expired { return .reveal }
            return expired ? .keepPrevious : .wait
        case .webVideo:
            // Normally the player says when it is playing.
            if progress.webDidFinish, waited >= 8 { return .reveal }
            return expired ? .keepPrevious : .wait
        case .countdown:
            // The clock itself is a picture, even without its background.
            return waited >= 8 ? .reveal : .wait
        case .camera, .ptzCamera, .pdf, .prompter, .black, .unavailable:
            return .reveal
        }
    }
}
