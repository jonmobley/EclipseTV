//
//  LibraryGridViewController+OverlayLive.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import AVFoundation
import UIKit

// MARK: - Camera / Web / PDF Live (Stay on Grid)

extension LibraryGridViewController {

    /// Camera tile tap: go live, or open the controller when already live.
    ///
    /// Opening the viewfinder does not touch output, so the lock does not gate it.
    /// A remote operator never presents locally, so its tile is never live here and
    /// the tap falls through to `presentCameraLiveOnOutput` to command the director.
    func presentCameraFromTile() {
        // After a Camera Preset, the plain tile means the plain feed: drop the
        // preset's frame first. Live already, that swap is the whole tap.
        if !ShowLiveSession.shared.isRemoteOperator, isCameraWearingPresetFrame {
            guard clearCameraPresetFrameForPlainCamera() else { return }
            if ExternalDisplayManager.shared.isCameraTileLive {
                Haptics.impactLight()
                return
            }
        }
        switch CameraStillRibbon.cameraTileTap(
            isCameraTileLive: ExternalDisplayManager.shared.isCameraTileLive
        ) {
        case .openController:
            Haptics.impactLight()
            onPresentCamera?()
        case .goLive:
            presentCameraLiveOnOutput()
        }
    }

    /// Puts Camera live on the grid without opening the controller.
    ///
    /// The no-UI path, matching `presentWebPageLive` / `presentPDFLive`: an
    /// operator's tap applied on the director must not pop a viewfinder there.
    /// A tile tap goes through `presentCameraFromTile` instead, and the phone
    /// viewfinder also opens from the live preview tap or ⋯ Camera Controls.
    func presentCameraLiveOnOutput() {
        guard !blockLiveChangeIfLocked() else { return }
        if sendShowLiveSelectIfOperator(.camera, itemId: nil) {
            Haptics.impactLight()
            return
        }
        if ExternalDisplayManager.shared.isCameraTileLive {
            return
        }
        isBlackSelected = false
        isLogoSelected = false
        isScreensaverSelected = false
        SlideshowPlaybackController.shared.stop()
        Task { @MainActor [weak self] in
            await self?.startCameraLiveOnOutput()
        }
    }

    /// Opens the phone browser or PDF reader for the website / PDF currently live.
    ///
    /// Reached from the live preview tap. The browser adopts the warm page, so the
    /// hero falls back to a static thumbnail while it is up.
    func presentControllerForLiveOverlay() {
        let mgr = ExternalDisplayManager.shared
        if mgr.isPrompterLive, let scriptId = PrompterController.shared.liveScriptId {
            presentPrompterOperator(scriptId: scriptId)
            return
        }
        if mgr.isPTZCameraLive {
            presentPTZCameraControls()
            return
        }
        if mgr.isWebLive,
           let pageId = mgr.liveWebPageId,
           let page = WebPageStore.shared.page(id: pageId) {
            presentWebPage(page)
            return
        }
        if mgr.isPDFLive,
           let doc = PDFStore.shared.documents.first(where: { $0.id == mgr.livePDFDocumentId }) {
            presentPDF(doc)
        }
    }

    /// Marks a saved website live without opening the phone browser.
    ///
    /// Used for a Show card tap (the hero then shows the page; tapping it opens
    /// the browser), an operator's tap applied on the director, Countdown reaching
    /// 0:00, and video links. ⋯ Preview and the hero tap open the browser via
    /// `presentWebPage`.
    ///
    /// Re-tapping the live card leaves the TV alone, so a page navigated or
    /// scrolled in the browser stays as it was left.
    ///
    /// YouTube / Vimeo / direct-file URLs play edge-to-edge instead of loading
    /// the desktop watch page.
    /// - Parameter afterTapPaints: A card tap: the haptic and the tap's own paint
    ///   come first and the web views (phone + TV) are made on the next turn, so a
    ///   cold website never holds the touch.
    func presentWebPageLive(_ page: WebPage, afterTapPaints: Bool = false) {
        guard !blockLiveChangeIfLocked() else { return }
        guard hasLiveOutputDestination else { return }
        if sendShowLiveSelectIfOperator(.web, itemId: page.id.uuidString) {
            Haptics.impactLight()
            return
        }
        let mgr = ExternalDisplayManager.shared
        if let link = page.videoLink {
            if mgr.isWebVideoLive, mgr.liveWebVideoPageId == page.id {
                return
            }
            SlideshowPlaybackController.shared.stop()
            mgr.presentWebVideo(link, pageId: page.id)
            announceAirPlayOverlayIfLinked()
            Haptics.impactLight()
            settleGridAfterLiveChange()
            return
        }
        if mgr.isWebLive, mgr.liveWebPageId == page.id {
            return
        }
        let goLive = { [weak self] in
            guard let self else { return }
            // Re-checked: the deferred turn may follow a second tap or a Lock.
            if mgr.isWebLive, mgr.liveWebPageId == page.id { return }
            if afterTapPaints, self.isLiveOutputLocked { return }
            SlideshowPlaybackController.shared.stop()
            WarmWebSessionPool.shared.warmIfNeeded(for: page)
            mgr.presentWeb(page.url, pageId: page.id)
            self.announceAirPlayOverlayIfLinked()
            self.settleGridAfterLiveChange()
        }
        Haptics.impactLight()
        if afterTapPaints {
            DispatchQueue.main.async(execute: goLive)
        } else {
            goLive()
        }
    }

    /// After an overlay goes live: settle the visible tiles' live strokes and the
    /// hero now, and leave the full three-grid reload (with its forced layout) for
    /// after this frame, as photo taps do.
    func settleGridAfterLiveChange() {
        syncVisibleShowTileLiveStrokes()
        refreshLiveHeader()
        scheduleGridReloadAfterFrame()
    }

    /// Marks a saved PDF live without opening the phone reader.
    ///
    /// Used for a Show card tap (the hero then shows the PDF to read in place),
    /// an operator's tap applied on the director and Countdown reaching 0:00.
    /// The hero's expand control and ⋯ Preview open the reader via `presentPDF`.
    /// Re-tapping the live card leaves the page where it was.
    func presentPDFLive(_ doc: SavedPDF) {
        guard !blockLiveChangeIfLocked() else { return }
        guard hasLiveOutputDestination else { return }
        if sendShowLiveSelectIfOperator(.pdf, itemId: doc.id.uuidString) {
            Haptics.impactLight()
            return
        }
        let mgr = ExternalDisplayManager.shared
        if mgr.isPDFLive, mgr.livePDFDocumentId == doc.id {
            return
        }
        guard let url = resolvedPDFFileURL(for: doc) else { return }
        SlideshowPlaybackController.shared.stop()
        mgr.presentPDF(url, documentId: doc.id)
        announceAirPlayOverlayIfLinked()
        Haptics.impactLight()
        settleGridAfterLiveChange()
    }

    /// File URL for a saved PDF, or an alert if the file is gone.
    func resolvedPDFFileURL(for doc: SavedPDF) -> URL? {
        if let url = PDFStore.shared.fileURL(for: doc.id) { return url }
        let alert = UIAlertController(
            title: "PDF Missing",
            message: "That file is no longer on this iPhone.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
        return nil
    }

    // MARK: - Camera Session

    /// Marks Background live after Camera closed while parked on that still.
    ///
    /// Only when nothing took over. Camera also ends because something else is going
    /// live, and that swap publishes the incoming source before it announces the
    /// camera's end — so a Background reading here is Background because the user
    /// chose it, not because the camera happened to be parked on it.
    func adoptBackgroundSelectionIfCameraCommitted() {
        let mgr = ExternalDisplayManager.shared
        guard !mgr.isCameraModeActive, !mgr.isOverlayLive,
              mgr.isShowingBackgroundStill else { return }
        isBlackSelected = false
        isScreensaverSelected = false
        isLogoSelected = true
        store.updateCurrentId(nil)
    }

    /// Requests permission, starts capture if needed, then pushes Camera live.
    private func startCameraLiveOnOutput() async {
        let granted = await CameraManager.shared.checkPermissions()
        guard granted else {
            presentCameraPermissionNeededAlert()
            return
        }
        guard view.window != nil else { return }
        if CameraManager.shared.isSessionRunning {
            finishPresentingCameraLiveOnOutput()
            return
        }
        // Cold start (0.5–1.5 s, more with retries): switch now. The output holds
        // the last camera frame until capture is running
        // (`PresentationViewController.finishCommitWhenPrimaryVisible`).
        CameraManager.shared.prepareAndStart {}
        finishPresentingCameraLiveOnOutput()
    }

    /// Unbinds the tile preview so AirPlay can take the one hardware layer.
    private func finishPresentingCameraLiveOnOutput() {
        guard view.window != nil else { return }
        if let cell = visibleCameraCell() {
            CameraManager.shared.captureLastFrame(from: cell.cameraPreview)
        }
        HomeCameraTilePreview.shared.unbind()
        ExternalDisplayManager.shared.presentCamera()
        announceAirPlayOverlayIfLinked()
        Haptics.impactLight()
        // The Camera tile itself must drop its live preview now (it gave the layer
        // to the output above); everything else can wait for the frame.
        if let path = visibleCameraIndexPath() {
            UIView.performWithoutAnimation { collectionView.reconfigureItems(at: [path]) }
        }
        settleGridAfterLiveChange()
    }

    private func presentCameraPermissionNeededAlert() {
        Haptics.error()
        let alert = UIAlertController(
            title: "Camera Access Needed",
            message: "Enable camera access in Settings to use the camera.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Open Settings", style: .default) { _ in
            if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
        })
        present(alert, animated: true)
    }
}
