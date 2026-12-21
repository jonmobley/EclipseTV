//
//  LibraryGridViewController+Screenshot.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Screenshot

/// The header's Screenshot button (2026-12-21, the Mac's feature): saves what
/// the audience is seeing as a new photo card in the open Show and the
/// Library. The live output is never touched.
extension LibraryGridViewController {

    /// What the Show page knows now, for `LiveScreenshot.plan(for:)`.
    var liveScreenshotState: LiveScreenshot.State {
        LiveScreenshot.State(
            isRemoteOperator: ShowLiveSession.shared.isRemoteOperator,
            heroShowsProgram: isShowMode && showsLiveHero && !isLiveFromOtherShow,
            isBlackout: isBlackSelected,
            isPhoneCameraLive: isLiveCameraHero,
            hasLiveVideoFile: heroPhonePreview == nil && liveHeader.scrubPreviewURL != nil,
            isExternalScreenAttached: ExternalDisplayManager.shared.isConnected,
            isHeroPhonePreview: heroPhonePreview != nil
        )
    }

    /// Takes the screenshot and files it; a toast says how it went.
    func takeLiveScreenshot() {
        switch LiveScreenshot.plan(for: liveScreenshotState) {
        case .unavailable(let message):
            Haptics.warning()
            showPresentationToast(message)
        case .cameraPhoto:
            // The camera's own full-size photo, the same as the hero's Take Photo.
            takeLiveCameraPhoto()
        case .blankFill:
            fileLiveScreenshot(LiveScreenshot.fill(
                OutputBlankKind.current.fillColor, aspect: heroAspect
            ))
        case .videoFrame:
            takeLiveVideoScreenshot()
        case .externalScreen:
            fileLiveScreenshot(
                ExternalDisplayManager.shared.audienceStill() ?? liveHeader.audienceStill()
            )
        case .hero:
            fileLiveScreenshot(liveHeader.audienceStill())
        }
    }

    // MARK: Private

    /// The live video's frame at the position it is showing now.
    private func takeLiveVideoScreenshot() {
        guard let url = liveHeader.scrubPreviewURL else {
            fileLiveScreenshot(nil)
            return
        }
        let seconds = liveVideoScreenshotPosition
        let showId = openShowId
        liveHeader.playScreenshotBlink()
        Haptics.impactLight()
        Task { @MainActor [weak self] in
            let frame = await LiveScreenshot.videoFrame(at: url, seconds: seconds)
            self?.fileLiveScreenshot(frame, showId: showId, blinks: false)
        }
    }

    /// The phone's own player when it plays the video, else the AirPlay player,
    /// else the position the Apple TV last reported.
    private var liveVideoScreenshotPosition: Double {
        if liveHeader.isLibraryVideoPreviewActive {
            return liveHeader.libraryVideoPlaybackState.currentTime
        }
        if let airPlay = ExternalDisplayManager.shared.presentationVC?.libraryVideoPlaybackState,
           airPlay.duration > 0 {
            return airPlay.currentTime
        }
        return liveHeader.controls.currentPosition
    }

    /// Files the picture as a new card and tells the operator.
    private func fileLiveScreenshot(
        _ image: UIImage?,
        showId: UUID? = nil,
        blinks: Bool = true
    ) {
        guard let image else {
            Haptics.warning()
            showPresentationToast(LiveScreenshot.nothingLiveMessage)
            return
        }
        if blinks {
            liveHeader.playScreenshotBlink()
            Haptics.impactLight()
        }
        CameraCaptureFiling.fileStill(image, showId: showId ?? openShowId)
        Haptics.success()
        showPresentationToast(LiveScreenshot.savedMessage)
    }
}
