//
//  LiveHeaderView+LibraryVideo.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import AVFoundation
import UIKit

// MARK: - In-Hero Library Video (phone-only live)

extension LiveHeaderView {

    /// True while the phone hero owns local library-video playback.
    var isLibraryVideoPreviewActive: Bool {
        libraryVideoPlayer != nil || webVideoPlayer != nil
    }

    /// Snapshot for transport chrome while the phone player is driving.
    var libraryVideoPlaybackState: PlaybackState {
        if let webVideoPlayer { return webVideoPlayer.playbackState }
        guard let player = libraryVideoPlayer,
              let item = player.currentItem else { return PlaybackState() }
        let duration = item.duration.seconds.isFinite ? item.duration.seconds : 0
        let current = player.currentTime().seconds.isFinite ? player.currentTime().seconds : 0
        let playing = player.timeControlStatus == .playing
        return PlaybackState(
            isPlaying: playing,
            currentTime: max(0, current),
            duration: max(0, duration)
        )
    }

    /// Plays a library video in the hero when there is no external display.
    ///
    /// Keeps the same player across `refreshLiveHeader` when `itemId` matches.
    func showLibraryVideoPreview(
        url: URL,
        itemId: String,
        isMuted: Bool,
        isLooping: Bool,
        crossfadesLoop: Bool = false,
        startAt: TimeInterval = 0,
        autoplay: Bool = true
    ) {
        // Only counts once the blend exists, so an unbuilt one doesn't restart the video.
        let blends = isLooping && crossfadesLoop && CrossfadeLoopComposer.hasBlend(for: url)
        if libraryVideoItemId == itemId, libraryVideoPlayer != nil,
           blends == libraryVideoBlendsLoop {
            libraryVideoPlayer?.isMuted = isMuted
            libraryVideoIsLooping = isLooping
            // A Fit / Fill change re-presents the same item, which lands here rather
            // than rebuilding the layer. Re-assert gravity or the hero keeps the old
            // framing while the tile and the TV move.
            applyLibraryVideoGravity(forId: itemId)
            PresentationAudioSession.activateIfNeeded(muted: isMuted)
            setStaticPreviewHidden(true)
            setLibraryVideoFullscreenAvailable(true)
            bringLibraryVideoChromeToFront()
            return
        }

        clearLibraryVideoPreview()
        clearWebPreview(parking: true)
        clearPDFPreview()
        clearScreensaverPreview()
        clearCameraPreview()

        let host = UIView()
        host.backgroundColor = .black
        host.clipsToBounds = true
        host.translatesAutoresizingMaskIntoConstraints = false
        insertSubview(host, at: 0)
        NSLayoutConstraint.activate([
            host.topAnchor.constraint(equalTo: topAnchor),
            host.bottomAnchor.constraint(equalTo: bottomAnchor),
            host.leadingAnchor.constraint(equalTo: leadingAnchor),
            host.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        libraryVideoHost = host

        PresentationAudioSession.activateIfNeeded(muted: isMuted)

        // A blended loop still restarts by seeking; its end matches its start.
        let blended = blends ? CrossfadeLoopComposer.cachedItem(for: url) : nil
        let player = blended.map { AVPlayer(playerItem: $0) } ?? AVPlayer(url: url)
        libraryVideoBlendsLoop = blended != nil
        player.isMuted = isMuted
        player.actionAtItemEnd = isLooping ? .none : .pause
        AirPlayVideoTransport.configureLayerOnlyPlayback(on: player)
        if startAt > 0.5 {
            let time = CMTime(seconds: startAt, preferredTimescale: 600)
            player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        libraryVideoPlayer = player
        libraryVideoItemId = itemId
        libraryVideoIsLooping = isLooping

        let layer = AVPlayerLayer(player: player)
        layer.frame = host.bounds
        host.layer.addSublayer(layer)
        libraryVideoLayer = layer
        applyLibraryVideoGravity(forId: itemId)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleLibraryVideoTap))
        host.addGestureRecognizer(tap)

        installLibraryVideoEndObserver(for: player)
        installLibraryVideoTimeObserver(for: player)

        setStaticPreviewHidden(true)
        setLibraryVideoFullscreenAvailable(true)
        bringLibraryVideoChromeToFront()
        VideoFocusCoordinator.shared.register(self)
        if autoplay {
            player.play()
        }
        pushLibraryVideoPlaybackToControls()
        applyCollapseChrome()
    }

    /// Frames the hero player to match the item's Fit / Fill choice.
    private func applyLibraryVideoGravity(forId itemId: String) {
        libraryVideoLayer?.videoGravity = MediaFitSettings.isFill(forId: itemId)
            ? .resizeAspectFill
            : .resizeAspect
    }

    /// Stops and removes the in-hero library video player.
    func clearLibraryVideoPreview() {
        VideoFocusCoordinator.shared.unregister(self)
        if let observer = libraryVideoEndObserver {
            NotificationCenter.default.removeObserver(observer)
            libraryVideoEndObserver = nil
        }
        if let token = libraryVideoTimeObserver, let player = libraryVideoPlayer {
            player.removeTimeObserver(token)
            libraryVideoTimeObserver = nil
        }
        libraryVideoPlayer?.pause()
        libraryVideoPlayer = nil
        webVideoPlayer?.tearDown()
        webVideoPlayer = nil
        libraryVideoBlendsLoop = false
        libraryVideoLayer?.removeFromSuperlayer()
        libraryVideoLayer = nil
        libraryVideoHost?.removeFromSuperview()
        libraryVideoHost = nil
        libraryVideoItemId = nil
        resetTransportChrome()
        setLibraryVideoFullscreenAvailable(false)
        setStaticPreviewHidden(false)
        applyCollapseChrome()
    }

    /// Toggles play/pause on the in-hero library video player.
    ///
    /// Play after the video finished restarts it from the top.
    @discardableResult
    func toggleLibraryVideoPlayback() -> Bool {
        if let webVideoPlayer {
            if webVideoPlayer.playbackState.isPlaying {
                webVideoPlayer.pause()
            } else {
                PresentationAudioSession.activateIfNeeded(muted: false)
                webVideoPlayer.play()
            }
            pushLibraryVideoPlaybackToControls()
            return true
        }
        guard let player = libraryVideoPlayer else { return false }
        if player.timeControlStatus == .playing {
            player.pause()
            pushLibraryVideoPlaybackToControls()
            return true
        }
        PresentationAudioSession.activateIfNeeded(muted: player.isMuted)
        let atEnd = AirPlayVideoTransport.isAtEnd(
            currentTime: player.currentTime().seconds,
            duration: player.currentItem?.duration.seconds ?? .nan
        )
        guard atEnd else {
            player.play()
            pushLibraryVideoPlaybackToControls()
            return true
        }
        player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) {
            [weak self, weak player] _ in
            player?.play()
            self?.pushLibraryVideoPlaybackToControls()
        }
        return true
    }

    /// Relative skip on the in-hero library video player.
    @discardableResult
    func skipLibraryVideo(by delta: TimeInterval) -> Bool {
        if let webVideoPlayer {
            return seekLibraryVideo(to: webVideoPlayer.playbackState.currentTime + delta)
        }
        guard let player = libraryVideoPlayer else { return false }
        let current = player.currentTime().seconds
        guard current.isFinite else { return false }
        let duration = player.currentItem?.duration.seconds ?? .nan
        var target = current + delta
        if duration.isFinite {
            target = min(max(0, target), duration)
        } else {
            target = max(0, target)
        }
        player.seek(
            to: CMTime(seconds: target, preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        ) { [weak self] _ in
            self?.pushLibraryVideoPlaybackToControls()
        }
        return true
    }

    /// Absolute seek on the in-hero library video player.
    @discardableResult
    func seekLibraryVideo(to position: TimeInterval) -> Bool {
        if let webVideoPlayer {
            webVideoPlayer.seek(to: position)
            pushLibraryVideoPlaybackToControls()
            return true
        }
        guard let player = libraryVideoPlayer else { return false }
        let duration = player.currentItem?.duration.seconds ?? .nan
        var target = max(0, position)
        if duration.isFinite { target = min(target, duration) }
        player.seek(
            to: CMTime(seconds: target, preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        ) { [weak self] _ in
            self?.pushLibraryVideoPlaybackToControls()
        }
        return true
    }

    /// Pauses the in-hero player (e.g. before opening fullscreen Preview).
    func pauseLibraryVideoPreview() {
        webVideoPlayer?.pause()
        libraryVideoPlayer?.pause()
        pushLibraryVideoPlaybackToControls()
    }

    /// Resumes the in-hero player after fullscreen Preview dismisses.
    ///
    /// - Parameter time: Optional seek so the hero matches where Preview left off.
    func resumeLibraryVideoPreview(at time: TimeInterval? = nil) {
        if let time, time > 0.5 {
            let cm = CMTime(seconds: time, preferredTimescale: 600)
            libraryVideoPlayer?.seek(
                to: cm, toleranceBefore: .zero, toleranceAfter: .zero
            )
        }
        if let player = libraryVideoPlayer {
            PresentationAudioSession.activateIfNeeded(muted: player.isMuted)
        }
        libraryVideoPlayer?.play()
        if let webVideoPlayer {
            PresentationAudioSession.activateIfNeeded(muted: false)
            webVideoPlayer.play()
        }
        pushLibraryVideoPlaybackToControls()
    }

    /// Keeps the player layer sized to the host after layout / collapse.
    func layoutLibraryVideoPreviewIfNeeded() {
        guard let host = libraryVideoHost else { return }
        libraryVideoLayer?.frame = host.bounds
    }

    /// Offers (or withdraws) fullscreen Preview for phone-local library video.
    ///
    /// The shared expand control renders it — this hero's body tap shows or hides
    /// the transport, so the control is the only way into Preview here.
    func setLibraryVideoFullscreenAvailable(_ available: Bool) {
        allowsLibraryVideoFullscreen = available
        syncExpandControl()
    }

    // MARK: - Private

    private func installLibraryVideoEndObserver(for player: AVPlayer) {
        libraryVideoEndObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: player.currentItem,
            queue: .main
        ) { [weak self, weak player] _ in
            guard let self, let player else { return }
            if self.libraryVideoIsLooping {
                player.seek(to: .zero)
                player.play()
            } else {
                player.pause()
                NotificationCenter.default.post(name: VideoEndDecision.didFinishNotification, object: nil)
            }
            self.pushLibraryVideoPlaybackToControls()
        }
    }

    private func installLibraryVideoTimeObserver(for player: AVPlayer) {
        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        libraryVideoTimeObserver = player.addPeriodicTimeObserver(
            forInterval: interval,
            queue: .main
        ) { [weak self] _ in
            self?.pushLibraryVideoPlaybackToControls()
        }
    }

    private func pushLibraryVideoPlaybackToControls() {
        let state = libraryVideoPlaybackState
        updatePlayback(state)
        noteLibraryVideoPlaybackForTransport(isPlaying: state.isPlaying)
    }

    private func bringLibraryVideoChromeToFront() {
        if let host = libraryVideoHost {
            insertSubview(host, at: 0)
        }
        bringWebPreviewChromeToFront()
        bringExpandControlToFront()
    }

    /// Like a video player: a tap shows or tucks the transport; play / pause is
    /// the button's job.
    @objc fileprivate func handleLibraryVideoTap() {
        guard !isCompactPresentation else { return }
        toggleTransportChrome()
    }
}

// MARK: - App Focus

extension LiveHeaderView: FocusSuspendableVideo {

    var isPlayingForFocus: Bool {
        if let webVideoPlayer { return webVideoPlayer.playbackState.isPlaying }
        guard let player = libraryVideoPlayer else { return false }
        return player.timeControlStatus != .paused
    }

    /// Goes through the transport helpers, not the player, so the scrubber and
    /// play button match the suspension instead of showing a video still playing.
    func suspendForFocusLoss() {
        pauseLibraryVideoPreview()
    }

    func resumeAfterFocusGain() {
        resumeLibraryVideoPreview()
    }
}
