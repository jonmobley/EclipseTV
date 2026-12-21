//
//  LibraryGridViewController+CameraTile.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import AVFoundation
import UIKit

// MARK: - Home Camera Tile Warm Preview

extension LibraryGridViewController {

    /// Starts capture when authorized so the idle Camera tile can show a live feed.
    /// Does not prompt — tap-to-live and the phone viewer own that.
    ///
    /// Attaches the preview layer immediately (last-frame placeholder), then starts
    /// the session when the app is active. Retries are owned by `CameraManager`.
    func warmHomeCameraPreview() {
        // Camera tile is Show-only and only when present on that Show's surface.
        guard cameraShowItemIndex != nil else { return }
        guard !ExternalDisplayManager.shared.isCameraModeActive else { return }
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else {
            return
        }
        // Fullscreen Camera is using the shared session — don't fight it.
        guard !isCameraControlPresented else { return }

        homeCameraWarmPreviewSuspended = false
        // Bind the tile to the session before startRunning so the first frames show.
        refreshVisibleCameraTilePreview()
        // Still running (camera just left the output): nothing to configure or
        // start, and reconfiguring a running session stalls the next switch.
        // The same when it was only about to stop: call the stop off.
        if CameraManager.shared.isSessionRunning,
           CameraManager.shared.wantsSessionRunning
            || CameraManager.shared.keepSessionIfStopPending() {
            return
        }
        CameraManager.shared.prepareAndStart { [weak self] in
            guard let self, !self.isCameraControlPresented else { return }
            self.refreshVisibleCameraTilePreview()
        }
    }

    /// The open Show has a Camera card on screen and the app is in front: capture
    /// keeps running when the camera leaves the output, since the tile shows it.
    var keepsCameraSessionWarm: Bool {
        isShowMode && cameraShowItemIndex != nil && view.window != nil
            && UIApplication.shared.applicationState == .active
            && !homeCameraWarmPreviewSuspended
    }

    /// The open Show lost its Camera card while capture ran only for that tile.
    func stopWarmCameraIfCardRemoved() {
        guard isShowMode, cameraShowItemIndex == nil,
              CameraManager.shared.wantsSessionRunning,
              !ExternalDisplayManager.shared.isCameraModeActive,
              !isCameraControlPresented
        else { return }
        CameraManager.shared.stopSession()
    }

    /// Freezes the Camera tile on a still before fullscreen Camera presents, so the
    /// shared preview layer handoff doesn't flash black under the animation.
    func parkHomeCameraTileForFullscreen() {
        homeCameraWarmPreviewSuspended = true
        if let cell = visibleCameraCell() {
            CameraManager.shared.captureLastFrame(from: cell.cameraPreview)
            cell.configureCamera(
                isLive: isShowGridItemLive(.camera),
                lastFrame: CameraManager.shared.lastFrame,
                parkedStill: ExternalDisplayManager.shared.cameraTileParkedStillImage,
                warmPreview: false,
                isLocked: isLiveOutputLocked
            )
        } else {
            CameraManager.shared.captureLastFrame(from: nil)
        }
    }

    /// Freezes + tears down the home tile preview when leaving the grid, unless
    /// fullscreen Camera or AirPlay still needs the session.
    func stopHomeCameraPreviewIfNeeded() {
        if ExternalDisplayManager.shared.isCameraModeActive { return }
        // Opening CameraLive — keep the warm session; don't blank the tile.
        if isCameraControlPresented { return }

        if let cell = visibleCameraCell() {
            CameraManager.shared.captureLastFrame(from: cell.cameraPreview)
            cell.parkCameraPreviewShowingLastFrame()
        }
        CameraManager.shared.stopSession()
    }

    /// Re-attaches the visible Camera tile after session start / Display Mode changes.
    ///
    /// Live comes from the resolved program, like every other tile. Reading
    /// `isCameraTileLive` straight off the manager here let this pass disagree with
    /// the grid it is painting into — it runs outside `cellForItemAt`, so it was the
    /// one write that could not be corrected by a reload.
    func refreshVisibleCameraTilePreview() {
        guard !ExternalDisplayManager.shared.isCameraModeActive,
              !isCameraControlPresented,
              !homeCameraWarmPreviewSuspended,
              let cell = visibleCameraCell()
        else {
            return
        }
        cell.configureCamera(
            isLive: isShowGridItemLive(.camera),
            lastFrame: CameraManager.shared.lastFrame,
            parkedStill: ExternalDisplayManager.shared.cameraTileParkedStillImage,
            warmPreview: true,
            isLocked: isLiveOutputLocked
        )
        cell.refreshLiveCameraPreview()
    }

    /// Updates only the tile's capture rotation after the phone turns.
    func syncVisibleCameraTileOrientation() {
        guard isHomeCameraPreviewEligible,
              let cell = visibleCameraCell()
        else {
            return
        }
        cell.syncLiveCameraPreviewOrientation()
    }

    /// Observes app-active + session-running so the tile stays live across launch
    /// and brief capture interruptions.
    func installHomeCameraPreviewObservers() {
        observe(UIApplication.didBecomeActiveNotification) { [weak self] _ in
            guard let self, self.isHomeCameraPreviewEligible else { return }
            self.warmHomeCameraPreview()
        }
        observe(CameraManager.sessionRunningDidChangeNotification) { [weak self] _ in
            guard let self, self.isHomeCameraPreviewEligible else { return }
            self.refreshVisibleCameraTilePreview()
        }
        observe(CameraManager.cameraPositionDidChangeNotification) { [weak self] _ in
            self?.liveHeader.layoutCameraPreviewIfNeeded()
            self?.syncLiveCameraFlipChrome()
        }
        // `queue: nil`: delivered synchronously on main, where the swap posts it with
        // the first new-lens frame in hand and enqueues that frame right after. A
        // main-queue observer would run after the enqueue and flash the old angle.
        observerTokens.append(
            NotificationCenter.default.addObserver(
                forName: CameraManager.previewRotationNeedsApplyNotification,
                object: nil,
                queue: nil,
                using: { [weak self] _ in
                    self?.liveHeader.layoutCameraPreviewIfNeeded()
                }
            )
        )
        // Flipping is blocked mid-movie — keep the hero control's state honest
        // however the recording was started or stopped.
        observe(CameraManager.recordingDidChangeNotification) { [weak self] _ in
            self?.syncLiveCameraFlipChrome()
        }
        // The grid is portrait-locked on iPhone, so a turn never reaches layout.
        observe(CameraManager.captureRotationAngleDidChangeNotification) { [weak self] _ in
            self?.liveHeader.layoutCameraPreviewIfNeeded()
        }
    }

    // MARK: - Private

    /// True when the home grid is on-screen and should own the warm camera preview.
    private var isHomeCameraPreviewEligible: Bool {
        guard isViewLoaded, view.window != nil else { return false }
        guard cameraShowItemIndex != nil else { return false }
        guard !ExternalDisplayManager.shared.isCameraModeActive else { return false }
        guard !isCameraControlPresented else { return false }
        return true
    }

    /// Whether fullscreen Camera is presented anywhere above this grid.
    var isCameraControlPresented: Bool {
        if Self.findCameraLive(in: self) != nil { return true }
        if let root = view.window?.rootViewController,
           Self.findCameraLive(in: root) != nil {
            return true
        }
        // Walk parents — present() is usually from iPhoneMainViewController.
        var candidate: UIViewController? = parent
        while let current = candidate {
            if current.presentedViewController is CameraLiveViewController {
                return true
            }
            if Self.findCameraLive(in: current) != nil { return true }
            candidate = current.parent
        }
        return false
    }

    private static func findCameraLive(in root: UIViewController) -> CameraLiveViewController? {
        if let camera = root as? CameraLiveViewController { return camera }
        if let camera = root.presentedViewController as? CameraLiveViewController {
            return camera
        }
        if let presented = root.presentedViewController,
           let camera = findCameraLive(in: presented) {
            return camera
        }
        for child in root.children {
            if let camera = findCameraLive(in: child) { return camera }
        }
        return nil
    }

    func visibleCameraCell() -> LibraryThumbnailCell? {
        guard let indexPath = visibleCameraIndexPath() else { return nil }
        return collectionView.cellForItem(at: indexPath) as? LibraryThumbnailCell
    }

    /// The Camera tile's index path when its cell is on screen.
    func visibleCameraIndexPath() -> IndexPath? {
        guard let showsSection = sectionIndex(for: .shows),
              let item = cameraShowItemIndex else { return nil }
        let indexPath = IndexPath(item: item, section: showsSection)
        return collectionView.indexPathsForVisibleItems.contains(indexPath) ? indexPath : nil
    }
}
