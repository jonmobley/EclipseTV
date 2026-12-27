//
//  PresentationViewController+Media.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit
import AVFoundation

// MARK: - Library Media (Image / Video)

extension PresentationViewController {

    /// Player gravity for a Fit / Fill choice.
    ///
    /// The two `AVLayerVideoGravity` values are the whole of what video framing can be:
    /// there is no video equivalent of a still's Custom crop, which pre-renders a
    /// bitmap. `.resize` is never used — it stretches.
    static func videoGravity(fill: Bool) -> AVLayerVideoGravity {
        fill ? .resizeAspectFill : .resizeAspect
    }

    /// Shows image/video host and applies Landscape / Vertical panel layout.
    func showMediaContainer() {
        mediaContainer.isHidden = false
        applyMediaLayout()
    }

    /// Hides library media and clears transforms.
    func hideMediaContainer() {
        mediaContainer.isHidden = true
        mediaContentView.transform = .identity
        mediaContentView.bounds = .zero
    }

    /// Sizes/rotates library media like camera: Vertical lays out tall then rotates
    /// into the 16:9 AirPlay framebuffer.
    func applyMediaLayout() {
        guard !mediaContainer.isHidden else { return }
        applyRotatedLayout(to: mediaContentView, in: mediaContainer, scale: 1)
        playerLayer?.frame = mediaContentView.bounds
        screensaverView?.frame = mediaContentView.bounds
    }

    /// Shows a still on the primary media surface.
    /// - Parameter fill: Crops the image to fill the panel instead of letterboxing it.
    ///   The Logo always fills regardless of this flag.
    /// - Parameter framing: When set, crops to that rect and letterboxes the result.
    func showImage(at url: URL, fill: Bool, framing: MediaFraming? = nil) {
        messageLabel.text = nil
        // A picture left over from earlier must not flash while this one loads.
        if imageView.isHidden { imageView.image = nil }
        imageView.isHidden = false
        imageView.alpha = 1.0
        let isLogo = LogoStore.shared.isLogoFileURL(url)
        if framing != nil, !isLogo {
            imageView.contentMode = .scaleAspectFit
        } else {
            imageView.contentMode = fill || isLogo
                ? .scaleAspectFill
                : .scaleAspectFit
        }
        teardownScreensaver()
        showMediaContainer()

        // Keep the already-decoded incoming still — clearing and re-decoding blinks.
        if adoptIncomingImageIfAvailable() {
            return
        }

        // Whatever is up stays up until the new picture is decoded.
        if url.isFileURL {
            imageLoadGeneration += 1
            let generation = imageLoadGeneration
            let panel = PresentationImageDecoder.panelPixelSize(
                for: view.window?.windowScene?.screen
            )
            let placement = PresentationImageDecoder.placement(
                fill: fill || isLogo, framing: isLogo ? nil : framing
            )
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let decoded = PresentationImageDecoder.decode(
                    fileURL: url,
                    panelPixelSize: panel,
                    placement: placement
                )
                let image: UIImage?
                if let framing, let decoded, !isLogo,
                   let crop = framing.resolvedRect(in: decoded.size) {
                    image = MediaAspect.framed(decoded, to: crop) ?? decoded
                } else {
                    image = decoded
                }
                DispatchQueue.main.async {
                    guard let self = self, generation == self.imageLoadGeneration else { return }
                    // A file that won't decode leaves the current picture up.
                    if let image { self.imageView.image = image }
                }
            }
        } else {
            imageRequest = RemoteImageLoader.shared.loadImage(from: url) { [weak self] image in
                guard let self else { return }
                if let framing, let image, !isLogo,
                   let crop = framing.resolvedRect(in: image.size) {
                    self.imageView.image = MediaAspect.framed(image, to: crop) ?? image
                } else {
                    self.imageView.image = image
                }
            }
        }
    }

    /// Copies the incoming overlay's decoded still onto the primary surface.
    ///
    /// The transition already waited for this decode before revealing. Clearing the
    /// primary and decoding the same file again is what showed a black frame and
    /// the spinner for a beat after every Crossfade, because images drop the overlay
    /// as soon as the commit runs rather than waiting for the primary to be ready.
    func adoptIncomingImageIfAvailable() -> Bool {
        guard isCommittingTransition, let image = incomingImageView?.image else {
            return false
        }
        imageLoadGeneration += 1
        imageView.image = image
        return true
    }

    /// Plays a video on the primary media surface (layer only — no TV transport chrome).
    /// - Parameter startAt: Absolute seconds to seek before the first `play()`.
    /// - Parameter autoplay: When false, parks on a decoded frame instead of playing.
    /// - Parameter fill: Crop to fill the panel instead of letterboxing.
    func showVideo(
        at url: URL,
        isLooping: Bool,
        isMuted: Bool,
        startAt: TimeInterval = 0,
        autoplay: Bool = true,
        fill: Bool = false,
        crossfadesLoop: Bool = false
    ) {
        messageLabel.text = nil
        imageView.isHidden = true
        teardownScreensaver()
        showMediaContainer()

        configureAudioSession(muted: isMuted)

        // Keep the already-decoded incoming player — a new AVPlayer flashes black.
        if adoptIncomingVideoIfAvailable() {
            // Re-assert gravity: the adopted layer was built for the incoming source,
            // and a Fit / Fill change re-presents the same URL.
            playerLayer?.videoGravity = Self.videoGravity(fill: fill)
            applyMediaLayout()
            installVideoTransportObserver()
            return
        }

        videoReadyObservation = nil
        let (player, looper) = makePresentationPlayer(
            url: url, isMuted: isMuted, isLooping: isLooping, crossfadesLoop: crossfadesLoop
        )
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = Self.videoGravity(fill: fill)
        mediaContentView.layer.insertSublayer(layer, at: 0)

        self.player = player
        self.playerLooper = looper
        self.playerLayer = layer
        applyMediaLayout()
        installVideoTransportObserver()

        if isLooping, looper == nil {
            loopObserver = makeSeekToZeroLoopObserver(for: player)
        } else if !isLooping {
            loopObserver = makeVideoEndedObserver(for: player)
        }

        AirPlayVideoTransport.start(
            player, at: startAt, autoplay: autoplay, url: url
        )
    }

    /// Builds the AirPlay player from a prewarmed item when available, else from `url`.
    ///
    /// Looping uses `AVQueuePlayer` + `AVPlayerLooper`, the same gapless mechanism
    /// EclipseTV uses, so a looped video has no visible seam on either output. The
    /// looper is returned so the caller can retain it; a plain `AVPlayer` with a
    /// seek-to-zero observer is the fallback only when no looper could be built.
    func makePresentationPlayer(
        url: URL,
        isMuted: Bool,
        isLooping: Bool,
        crossfadesLoop: Bool = false
    ) -> (player: AVPlayer, looper: AVPlayerLooper?) {
        let item = (isLooping && crossfadesLoop ? crossfadeLoopItem(for: url) : nil)
            ?? PresentationPrewarmer.shared.takeItem(matching: url)
            ?? AVPlayerItem(url: url)
        let player: AVPlayer
        var looper: AVPlayerLooper?
        if isLooping {
            let queue = AVQueuePlayer()
            queue.actionAtItemEnd = .advance
            let candidate = AVPlayerLooper(player: queue, templateItem: item)
            if candidate.status == .failed {
                queue.removeAllItems()
                queue.insert(item, after: nil)
                queue.actionAtItemEnd = .none
            } else {
                looper = candidate
            }
            player = queue
        } else {
            player = AVPlayer(playerItem: item)
            player.actionAtItemEnd = .pause
        }
        player.isMuted = isMuted
        AirPlayVideoTransport.configureLayerOnlyPlayback(on: player)
        AirPlayVideoTransport.configurePlaybackTiming(on: player, url: url)
        return (player, looper)
    }

    /// Seek-to-zero loop used only when `AVPlayerLooper` is unavailable.
    func makeSeekToZeroLoopObserver(for player: AVPlayer) -> NSObjectProtocol {
        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: player.currentItem,
            queue: .main
        ) { [weak player] _ in
            player?.seek(to: .zero)
            player?.play()
        }
    }

    /// Tells the grid a non-looping video reached its end, so Next / Screensaver can run.
    func makeVideoEndedObserver(for player: AVPlayer) -> NSObjectProtocol {
        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: player.currentItem,
            queue: .main
        ) { [weak self] _ in
            // A video held while the next item loads is no longer the live one.
            if MainActor.assumeIsolated({ self?.isTransitionInFlight == true }) { return }
            NotificationCenter.default.post(name: VideoEndDecision.didFinishNotification, object: nil)
        }
    }

    /// Moves the incoming overlay player onto the primary surface without rebuilding.
    ///
    /// The transition already waited for a displayed frame. Recreating `AVPlayer`
    /// here is what flashed black at the start of live video.
    func adoptIncomingVideoIfAvailable() -> Bool {
        guard let player = incomingPlayer, let layer = incomingPlayerLayer else {
            return false
        }
        incomingVideoReadyObservation = nil
        incomingLayerReadyObservation = nil
        if let loop = incomingLoopObserver {
            loopObserver = loop
            incomingLoopObserver = nil
        }
        playerLooper = incomingPlayerLooper
        incomingPlayerLooper = nil
        incomingPlayer = nil
        incomingPlayerLayer = nil
        layer.removeFromSuperlayer()
        mediaContentView.layer.insertSublayer(layer, at: 0)
        self.player = player
        self.playerLayer = layer
        return true
    }

    /// Plays the muted looping Screensaver (aspect fill).
    ///
    /// - Parameter crossfade: Blend the loop point; false plays a hard, gapless loop.
    func showScreensaver(at url: URL, crossfade: Bool = true) {
        messageLabel.text = nil
        imageView.isHidden = true
        showMediaContainer()

        // Keep the already-decoded incoming loop — a new player flashes black.
        if adoptIncomingScreensaverIfAvailable() {
            applyMediaLayout()
            return
        }

        teardownScreensaver()
        let view = SeamlessLoopPlayerView(url: url, crossfadesAtLoop: crossfade)
        view.frame = mediaContentView.bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        mediaContentView.insertSubview(view, at: 0)
        screensaverView = view
        applyMediaLayout()
        view.play()
    }

    /// Moves the incoming Screensaver onto the primary surface without rebuilding.
    func adoptIncomingScreensaverIfAvailable() -> Bool {
        guard let screensaver = incomingScreensaverView else { return false }
        incomingScreensaverView = nil
        screensaver.removeFromSuperview()
        screensaver.translatesAutoresizingMaskIntoConstraints = true
        screensaver.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        screensaver.frame = mediaContentView.bounds
        mediaContentView.insertSubview(screensaver, at: 0)
        screensaverView = screensaver
        return true
    }

    /// Activates playback audio for AirPlay video / web media (no-op when muted).
    func configureAudioSession(muted: Bool) {
        PresentationAudioSession.activateIfNeeded(muted: muted)
    }

    func teardownPlayer() {
        removeVideoTransportObserver()
        videoReadyObservation = nil
        if let loopObserver = loopObserver {
            NotificationCenter.default.removeObserver(loopObserver)
            self.loopObserver = nil
        }
        playerLooper?.disableLooping()
        playerLooper = nil
        player?.pause()
        player = nil
        playerLayer?.removeFromSuperlayer()
        playerLayer = nil
        teardownScreensaver()
    }

    /// Stops and removes the seamless Screensaver host.
    func teardownScreensaver() {
        screensaverView?.stop()
        screensaverView?.removeFromSuperview()
        screensaverView = nil
    }

    /// Shows an unavailable placeholder thumbnail on the primary media surface.
    func showUnavailable(thumbnail: UIImage?) {
        messageLabel.text = nil
        imageView.contentMode = .scaleAspectFit
        imageView.alpha = 1.0
        imageView.image = thumbnail
        imageView.isHidden = thumbnail == nil
        if thumbnail != nil {
            setIdleBrandVisible(false)
            showMediaContainer()
        } else {
            hideMediaContainer()
            setIdleBrandVisible(true)
        }
    }
}
