//
//  LibraryGridViewController+WebVideo.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Live Web Video

extension LibraryGridViewController {

    /// Hero for a live video link: plays it when the phone is the output, else shows
    /// the poster framed (Fit / Fill) as the TV frames the video.
    func applyWebVideoLiveHeader() {
        let mgr = ExternalDisplayManager.shared
        let page = mgr.liveWebVideoPageId.flatMap { WebPageStore.shared.page(id: $0) }
        let phonePlays = page?.videoLink != nil
            && LiveOutputRouting.phoneHeroPlaysLibraryVideo(
                airPlayConnected: LiveOutputRouting.projectorAvailable,
                eclipseTVOnline: store.isOnline,
                practiceMode: prefersDisconnectedLivePreview,
                isRemoteOperator: ShowLiveSession.shared.isRemoteOperator
            )
        let fit = page.map { MediaFitSettings.mode(forId: $0.id.uuidString) } ?? .fit
        liveHeader.configureOverlay(
            title: page?.title ?? "Video",
            systemImage: "play.rectangle.fill",
            fillColor: .black,
            thumbnail: page.flatMap { WebThumbnailStore.shared.image(for: $0.id) },
            thumbnailContentMode: fit.contentMode,
            keepVideoPreview: phonePlays,
            showsTransport: true
        )
        if phonePlays, let page, let link = page.videoLink {
            liveHeader.showWebVideoPreview(link: link, itemId: page.id.uuidString)
            liveHeader.updatePlayback(liveHeader.libraryVideoPlaybackState)
        } else {
            liveHeader.updatePlayback(mgr.libraryVideoPlaybackState)
        }
    }

    /// Fit / Fill for a video link's ⋯ menu.
    func webVideoFitMenu(for page: WebPage) -> UIMenu {
        MediaFitMenu.make(
            forId: page.id.uuidString,
            offersFitFill: true,
            allowsCustom: false,
            onSelectFit: { [weak self] mode in
                self?.applyWebVideoFit(mode, to: page)
            },
            onCustom: {}
        )
    }

    private func applyWebVideoFit(_ mode: MediaFitMode, to page: WebPage) {
        let id = page.id.uuidString
        guard MediaFitSettings.mode(forId: id) != mode else { return }
        MediaFitSettings.setMode(mode, forId: id)
        Haptics.selection()
        ExternalDisplayManager.shared.refreshLiveWebVideoFit()
        reloadLibraryGrid()
        refreshLiveHeader()
    }
}
