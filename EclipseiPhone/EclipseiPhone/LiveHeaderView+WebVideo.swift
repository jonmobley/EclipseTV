//
//  LiveHeaderView+WebVideo.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - In-Hero Web Video (phone-only live)

extension LiveHeaderView {

    /// Plays a video link in the hero when there is no external display.
    ///
    /// Shares the library video's slot (`libraryVideoHost` / `libraryVideoItemId`), so
    /// transport, Freeze, focus loss and teardown all reach it the same way. Keeps the
    /// same player across `refreshLiveHeader`.
    func showWebVideoPreview(link: WebVideoLink, itemId: String) {
        let fill = MediaFitSettings.isFill(forId: itemId)
        if case .directFile(let url) = link {
            showLibraryVideoPreview(url: url, itemId: itemId, isMuted: false, isLooping: false)
            // Full-screen Preview only knows library files.
            setLibraryVideoFullscreenAvailable(false)
            return
        }
        if let player = webVideoPlayer, libraryVideoItemId == itemId, player.link == link {
            player.setFill(fill)
            setStaticPreviewHidden(true)
            return
        }
        clearLibraryVideoPreview()
        clearWebPreview(parking: true)
        clearPDFPreview()
        clearScreensaverPreview()
        clearCameraPreview()
        guard let player = WebVideoHeroPlayer(link: link, fill: fill) else { return }

        PresentationAudioSession.activateIfNeeded(muted: false)
        let host = UIView()
        host.backgroundColor = .black
        host.clipsToBounds = true
        installWebVideoSubview(host, in: self, at: 0)
        installWebVideoSubview(player.webView, in: host, at: 0)
        host.addGestureRecognizer(UITapGestureRecognizer(
            target: self, action: #selector(handleWebVideoTap)
        ))
        libraryVideoHost = host
        libraryVideoItemId = itemId
        webVideoPlayer = player
        player.onPlaybackChange = { [weak self] in
            guard let self else { return }
            let state = self.libraryVideoPlaybackState
            self.updatePlayback(state)
            self.noteLibraryVideoPlaybackForTransport(isPlaying: state.isPlaying)
        }
        setStaticPreviewHidden(true)
        bringWebPreviewChromeToFront()
        VideoFocusCoordinator.shared.register(self)
    }

    /// A tap shows or tucks the transport, like library video.
    @objc fileprivate func handleWebVideoTap() {
        guard !isCompactPresentation else { return }
        toggleTransportChrome()
    }

    private func installWebVideoSubview(_ child: UIView, in parent: UIView, at index: Int) {
        child.translatesAutoresizingMaskIntoConstraints = false
        parent.insertSubview(child, at: index)
        NSLayoutConstraint.activate([
            child.topAnchor.constraint(equalTo: parent.topAnchor),
            child.bottomAnchor.constraint(equalTo: parent.bottomAnchor),
            child.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
            child.trailingAnchor.constraint(equalTo: parent.trailingAnchor)
        ])
    }
}
