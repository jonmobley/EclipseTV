//
//  LiveScreenshot.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import AVFoundation
import UIKit

// MARK: - LiveScreenshot

/// The header's Screenshot button: saves the picture the audience is seeing as
/// a new photo card in the open Show, as on the Mac (same word, same camera
/// icon). It never changes what is live.
///
/// Thread Safety: Value rules - safe from any thread. Image helpers are main actor.
enum LiveScreenshot {

    /// Word and icon, the Mac's (`StageScreenshotButton`). Keep them in step.
    static let title = "Screenshot"
    static let systemImage = "camera.viewfinder"
    /// Shown once the new card is filed.
    static let savedMessage = "Screenshot saved"
    /// Long side of a picture drawn from the phone's own preview.
    static let targetLongSide: CGFloat = 1920

    // MARK: Plan

    /// Where the audience picture comes from.
    enum Plan: Equatable {
        /// Blackout is on: a plain black or white picture.
        case blankFill
        /// The phone camera is live: a full photo from the camera itself.
        case cameraPhoto
        /// A library video is live: its frame at the current position.
        case videoFrame
        /// An AirPlay / HDMI screen is attached: that screen's own picture.
        case externalScreen
        /// The live preview on this phone, without its buttons and badges.
        case hero
        /// Nothing to capture; the message says why.
        case unavailable(String)
    }

    /// What the Show page knows when the button is tapped.
    struct State: Equatable {
        var isRemoteOperator = false
        /// The live preview is on screen and shows this Show's own output.
        var heroShowsProgram = true
        var isBlackout = false
        var isPhoneCameraLive = false
        /// The live card is a video whose file is on this phone.
        var hasLiveVideoFile = false
        var isExternalScreenAttached = false
        /// A phone-only Preview has borrowed the hero (Lock, Freeze or Blackout hold).
        var isHeroPhonePreview = false
    }

    static let remoteOperatorMessage = "Take the screenshot on the phone running the Show."
    static let nothingLiveMessage = "Nothing live to capture."
    static let previewMessage = "Go back to live to take a screenshot."

    /// Picks the source. Order matters: Blackout covers everything, the camera
    /// and video have their own full-quality sources, a real screen beats the
    /// phone's preview, and a borrowed hero is not the audience picture.
    static func plan(for state: State) -> Plan {
        if state.isRemoteOperator { return .unavailable(remoteOperatorMessage) }
        guard state.heroShowsProgram else { return .unavailable(nothingLiveMessage) }
        if state.isBlackout { return .blankFill }
        if state.isPhoneCameraLive { return .cameraPhoto }
        if state.hasLiveVideoFile { return .videoFrame }
        if state.isExternalScreenAttached { return .externalScreen }
        if state.isHeroPhonePreview { return .unavailable(previewMessage) }
        return .hero
    }

    // MARK: Pictures

    /// Pixel size for a picture of the given shape, long side `targetLongSide`.
    /// - Parameter aspect: Width over height
    static func pixelSize(aspect: CGFloat) -> CGSize {
        let safe = aspect.isFinite && aspect > 0 ? aspect : 16.0 / 9.0
        if safe >= 1 {
            return CGSize(width: targetLongSide, height: (targetLongSide / safe).rounded())
        }
        return CGSize(width: (targetLongSide * safe).rounded(), height: targetLongSide)
    }

    /// A plain picture in the output's shape (Blackout's black or white).
    @MainActor
    static func fill(_ color: UIColor, aspect: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = pixelSize(aspect: aspect)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }

    /// The video's frame at `seconds`, upright, at the file's own size.
    static func videoFrame(at url: URL, seconds: Double) async -> UIImage? {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        // The exact frame on screen, not the nearest keyframe.
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let time = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
        if let exact = try? await generator.image(at: time).image {
            return UIImage(cgImage: exact)
        }
        // Some files refuse an exact seek near their end; take the nearest frame.
        generator.requestedTimeToleranceBefore = .positiveInfinity
        generator.requestedTimeToleranceAfter = .positiveInfinity
        guard let near = try? await generator.image(at: time).image else { return nil }
        return UIImage(cgImage: near)
    }
}
