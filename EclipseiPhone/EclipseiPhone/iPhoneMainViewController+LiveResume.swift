//
//  iPhoneMainViewController+LiveResume.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Picking up where the app was left

/// iOS closes a backgrounded app whenever it wants the memory, so the open Show,
/// what was live and the full-screen page are written down on the way out and put
/// back on the next launch.
extension iPhoneMainViewController {

    /// Writes down the current state. Called as the app resigns active.
    func saveLiveResumeState() {
        // Camera Mode has its own restore.
        guard !CameraOperatorMode.shared.isActive else { return }
        let grid = libraryViewController
        let program = ShowLiveSession.shared.isRemoteOperator ? nil : grid.resolvedShowProgram
        let screen = liveResumeScreen()
        guard grid.openShowId != nil || screen != nil else {
            LiveResumeStore().save(nil)
            return
        }
        LiveResumeStore().save(LiveResumeState(
            savedAt: Date(),
            showId: grid.openShowId,
            liveKind: program?.kind,
            liveItemId: program?.itemId,
            isBlackout: grid.isBlackSelected,
            screen: screen
        ))
    }

    /// Reopens the Show, puts the same item live and brings back the full-screen page.
    func restoreLiveResumeState(_ state: LiveResumeState) {
        let grid = libraryViewController
        if let showId = state.showId {
            guard LocalAlbumStore.shared.album(id: showId) != nil else { return }
            grid.openLocalAlbum(id: showId)
            restoreLiveItem(from: state)
        }
        // A moment later: the camera goes live from the grid a turn after it is
        // asked, and needs the grid still on screen and Blackout not yet on top.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self else { return }
            let grid = self.libraryViewController
            if state.showId != nil, state.isBlackout, !grid.isBlackSelected {
                grid.toggleBlackLive()
            }
            if let screen = state.screen {
                self.restoreScreen(screen, from: state)
            }
        }
    }

    // MARK: - Private

    private func liveResumeScreen() -> LiveResumeState.Screen? {
        var presented = presentedViewController
        while let current = presented {
            let top = (current as? UINavigationController)?.topViewController ?? current
            if top is CameraLiveViewController { return .camera }
            if top is WebRemoteViewController || top is PDFRemoteViewController {
                return .liveViewer
            }
            presented = current.presentedViewController
        }
        return nil
    }

    private func liveResumeItem(from state: LiveResumeState) -> ShowGridItem? {
        guard let kind = state.liveKind else { return nil }
        let program = ShowProgram(kind: kind, itemId: state.liveItemId)
        let items = libraryViewController.openShowGridItems
        var presetFrameIds: Set<String> = []
        for case .cameraPreset(let frameId) in items {
            presetFrameIds.insert(frameId.uuidString)
        }
        return items.first { program.matches($0, cameraPresetFrameIds: presetFrameIds) }
    }

    /// Countdowns, slideshows, polls and the Prompter are left stopped: they run on a
    /// clock or a room that did not survive the app closing.
    private func restoreLiveItem(from state: LiveResumeState) {
        guard let item = liveResumeItem(from: state) else { return }
        let grid = libraryViewController
        switch item {
        case .media(let media):
            grid.presentMedia(media, videoStartsPaused: true)
        case .website(let page):
            grid.presentWebPageLive(page)
        case .pdf(let doc):
            grid.presentPDFLive(doc)
        case .camera:
            grid.presentCameraLiveOnOutput()
        case .cameraPreset(let frameId):
            grid.presentCameraPreset(frameId: frameId, opensControllerWhenLive: false)
        case .logo:
            grid.presentLogoLive()
        case .screensaver:
            grid.presentScreensaverLive()
        case .slideshow, .livePoll, .countdown, .ptzCamera, .prompter,
             .template, .unresolved, .add:
            break
        }
    }

    private func restoreScreen(_ screen: LiveResumeState.Screen, from state: LiveResumeState) {
        guard presentedViewController == nil else { return }
        switch screen {
        case .camera:
            presentCameraLive()
        case .liveViewer:
            // Only for what was live: opening the browser or reader puts its page live.
            switch liveResumeItem(from: state) {
            case .website(let page):
                libraryViewController.presentWebPage(page)
            case .pdf(let doc):
                libraryViewController.presentPDF(doc)
            default:
                break
            }
        }
    }
}
