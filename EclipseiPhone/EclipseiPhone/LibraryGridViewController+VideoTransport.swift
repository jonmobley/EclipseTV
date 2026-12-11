//
//  LibraryGridViewController+VideoTransport.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation

// MARK: - Live Hero Video Remote

extension LibraryGridViewController {

    /// Play/pause: in-hero phone player, else AirPlay, and EclipseTV when linked.
    func handleLiveVideoPlayPause() {
        // A phone preview's player is the only thing transport may touch.
        if heroPhonePreview != nil { _ = liveHeader.toggleLibraryVideoPlayback(); return }
        if sendShowLiveCommandIfOperator(.videoToggle) { return }
        if liveHeader.toggleLibraryVideoPlayback() { return }
        if liveHeader.toggleWebVideoPlayback() { return }
        let airPlay = ExternalDisplayManager.shared.toggleLibraryVideoPlayback()
        if store.isOnline {
            connectionManager.sendPlaybackCommand(action: .toggle, position: nil)
        }
        if airPlay { applyAirPlayVideoPlaybackToHero() }
    }

    /// Skip: in-hero phone player, else AirPlay, and EclipseTV when linked.
    func handleLiveVideoSkip(by delta: TimeInterval) {
        // A phone preview's player is the only thing transport may touch.
        if heroPhonePreview != nil { _ = liveHeader.skipLibraryVideo(by: delta); return }
        if sendShowLiveCommandIfOperator(.videoSkip, value: delta) { return }
        if liveHeader.skipLibraryVideo(by: delta) { return }
        if liveHeader.skipWebVideo(by: delta) { return }
        let airPlay = ExternalDisplayManager.shared.skipLibraryVideo(by: delta)
        if store.isOnline {
            connectionManager.sendPlaybackCommand(action: .skip, position: delta)
        }
        if airPlay { applyAirPlayVideoPlaybackToHero() }
    }

    /// Seek: in-hero phone player, else AirPlay, and EclipseTV when linked.
    func handleLiveVideoSeek(to position: TimeInterval) {
        // A phone preview's player is the only thing transport may touch.
        if heroPhonePreview != nil { _ = liveHeader.seekLibraryVideo(to: position); return }
        if sendShowLiveCommandIfOperator(.videoSeek, value: position) { return }
        if liveHeader.seekLibraryVideo(to: position) { return }
        if liveHeader.seekWebVideo(to: position) { return }
        let airPlay = ExternalDisplayManager.shared.seekLibraryVideo(to: position)
        if store.isOnline {
            connectionManager.sendPlaybackCommand(action: .seek, position: position)
        }
        if airPlay { applyAirPlayVideoPlaybackToHero() }
    }

    /// Practice Mode plays in the hero; AirPlay / EclipseTV uses a black monitor.
    ///
    /// Reads `projectorAvailable`, like every other affordance: a display the scene
    /// accessory has reported but not yet attached is still program output, so the
    /// hero must show the monitor rather than play a second copy on the phone.
    func applyLibraryVideoLiveHeader(item: LibraryItemDTO) {
        let mgr = ExternalDisplayManager.shared
        let phonePlays = LiveOutputRouting.phoneHeroPlaysLibraryVideo(
            airPlayConnected: LiveOutputRouting.projectorAvailable,
            eclipseTVOnline: store.isOnline,
            practiceMode: prefersDisconnectedLivePreview,
            isRemoteOperator: ShowLiveSession.shared.isRemoteOperator
        )
        if phonePlays, let url = LocalMediaStore.shared.localURL(forId: item.id) {
            liveHeader.configure(
                with: item,
                thumbnail: nil,
                isOnline: store.isOnline,
                showsLocalTransport: true
            )
            let startAt = mgr.currentVideoPlaybackTime(forItemId: item.id)
                ?? mgr.lastPresentedVideoStartAt(forItemId: item.id)
            liveHeader.showLibraryVideoPreview(
                url: url,
                itemId: item.id,
                isMuted: item.isMuted ?? false,
                isLooping: item.isLooping ?? false,
                crossfadesLoop: item.crossfadesLoop ?? false,
                startAt: startAt
            )
            liveHeader.updatePlayback(liveHeader.libraryVideoPlaybackState)
            return
        }

        liveHeader.configure(
            with: item,
            thumbnail: nil,
            isOnline: store.isOnline,
            showsLocalTransport: mgr.isLibraryVideoLive || store.isOnline,
            usesRemoteVideoMonitor: true
        )
        liveHeader.clearLibraryVideoPreview()
        if mgr.isLibraryVideoLive {
            liveHeader.updatePlayback(mgr.libraryVideoPlaybackState)
        } else {
            liveHeader.updatePlayback(store.playback)
        }
    }

    /// A live video link: with nothing connected the hero plays it (YouTube / Vimeo
    /// in the embed player, a direct file in the hero's own player); otherwise the
    /// hero is the poster plus a remote for the AirPlay screen.
    func applyWebVideoLiveHeader() {
        let mgr = ExternalDisplayManager.shared
        let pageId = mgr.liveWebVideoPageId
        let page = pageId.flatMap { WebPageStore.shared.page(id: $0) }
        let link = page?.videoLink
        let title = page?.title ?? link?.providerName ?? "Video"
        let thumb = pageId.flatMap { WebThumbnailStore.shared.image(for: $0) }
        let phonePlays = link != nil && LiveOutputRouting.phoneHeroPlaysLibraryVideo(
            airPlayConnected: LiveOutputRouting.projectorAvailable,
            eclipseTVOnline: store.isOnline,
            practiceMode: prefersDisconnectedLivePreview,
            isRemoteOperator: ShowLiveSession.shared.isRemoteOperator
        )
        liveHeader.configureOverlay(
            title: title,
            systemImage: "play.rectangle.fill",
            fillColor: phonePlays ? .black : .mediaPlaceholder,
            thumbnail: thumb,
            keepHeroVideo: phonePlays,
            showsTransport: true
        )
        guard phonePlays, let link else {
            liveHeader.updatePlayback(mgr.libraryVideoPlaybackState)
            return
        }
        switch link {
        case .directFile(let url):
            liveHeader.showLibraryVideoPreview(
                url: url,
                itemId: "webvideo:\(url.absoluteString)",
                isMuted: false,
                isLooping: false,
                offersFullscreen: false
            )
            liveHeader.updatePlayback(liveHeader.libraryVideoPlaybackState)
        case .youTube, .vimeo:
            liveHeader.showWebVideoPreview(link)
            liveHeader.updatePlayback(liveHeader.webVideoPreviewState)
        }
    }

    /// Scrubber follows AirPlay when that player is live; otherwise EclipseTV state.
    func applyAirPlayVideoPlaybackToHero() {
        let mgr = ExternalDisplayManager.shared
        guard mgr.isLibraryVideoLive else { return }
        // Operators scrub against this; whole-second state dedupes to ~1 Hz.
        broadcastShowLiveSnapshotIfNeeded()
        if !liveHeader.wantsPlaybackControls {
            refreshLiveHeader()
            return
        }
        liveHeader.updatePlayback(mgr.libraryVideoPlaybackState)
    }
}
