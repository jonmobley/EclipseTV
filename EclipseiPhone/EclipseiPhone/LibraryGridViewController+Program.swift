//
//  LibraryGridViewController+Program.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Resolved Program

extension LibraryGridViewController {

    /// The one item or tool this device has on live output, if any.
    ///
    /// Director / standalone only — an operator phone follows the director's
    /// snapshot instead (`isShowGridItemLiveRemotely`).
    var resolvedShowProgram: ShowProgram? {
        ShowProgramResolver.resolve(showProgramState())
    }

    /// The program on real output, which is the same thing minus Practice.
    ///
    /// Questions about who holds the projector — the foreign-Show mini preview, the
    /// Home Show cards, the snapshot operators follow — have to leave Practice out.
    /// A rehearsal has no room and no output, so counting it would announce that
    /// another Show owns a display with nothing on it.
    var outputOwningShowProgram: ShowProgram? {
        ShowProgramResolver.resolve(showProgramState(includingPracticePoll: false))
    }

    /// Samples every store that can own live output into one value.
    ///
    /// - Parameter includingPracticePoll: Practice is a phone rehearsal with no
    ///   room and no output, so the snapshot sent to operators leaves it out.
    func showProgramState(includingPracticePoll: Bool = true) -> ShowProgramState {
        let mgr = ExternalDisplayManager.shared
        let poll = QuestPollSessionStore.shared
        var state = ShowProgramState()
        state.isBlackSelected = isBlackSelected
        // Only the camera survives Blackout, and it isn't on screen there.
        state.isOverlayLive = mgr.isOverlayLive && !mgr.isBlackLive
        state.isCameraTileLive = mgr.isCameraTileLive
        state.cameraFrameId = mgr.isCameraTileLive ? CameraFrameStore.shared.selectedId : nil
        state.isPTZCameraLive = mgr.isPTZCameraLive
        state.countdownId = mgr.isCountdownLive
            ? CountdownController.shared.liveCountdownId
            : nil
        state.isPrompterLive = mgr.isPrompterLive
        state.prompterScriptId = PrompterController.shared.liveScriptId
        state.questPollMembershipId = mgr.isQuestPollLive ? poll.membershipId : nil
        state.webPageId = mgr.isWebLive ? mgr.liveWebPageId : nil
        state.webVideoPageId = mgr.isWebVideoLive ? mgr.liveWebVideoPageId : nil
        state.pdfDocumentId = mgr.isPDFLive ? mgr.livePDFDocumentId : nil
        state.slideshowId = SlideshowPlaybackController.shared.activeSlideshowId
        state.isLogoSelected = isLogoSelected
        state.isScreensaverSelected = isScreensaverSelected
        state.mediaId = store.currentId
        state.practicePollMembershipId = includingPracticePoll
            ? poll.practiceMembershipId
            : nil
        return state
    }

    /// Whether `show` contains the live program item.
    ///
    /// Camera, Background, Screensaver, and Blackout are global tools and belong to no
    /// Show. Media, pages, and PDFs are members by id; slideshows, countdowns, and polls
    /// record their Show on the model, since their tokens live on the surface only.
    func showOwnsLiveProgram(_ show: LocalAlbum) -> Bool {
        // The Prompter has no member id; the controller knows whose script is out.
        if outputOwningShowProgram?.kind == .prompter {
            return PrompterController.shared.liveShowId == show.id
        }
        guard let program = outputOwningShowProgram, let itemId = program.itemId else {
            return false
        }
        switch program.kind {
        case .media, .web, .pdf:
            return show.itemIds.contains(itemId)
        case .slideshow:
            return UUID(uuidString: itemId)
                .flatMap { SlideshowStore.shared.slideshow(id: $0) }?.showId == show.id
        case .countdown:
            return UUID(uuidString: itemId)
                .flatMap { CountdownStore.shared.countdown(id: $0) }?.showId == show.id
        case .livePoll:
            return UUID(uuidString: itemId)
                .flatMap { LivePollStore.shared.poll(id: $0) }?.showId == show.id
        case .camera, .ptzCamera, .logo, .screensaver, .black, .prompter:
            return false
        }
    }
}
