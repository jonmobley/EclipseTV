//
//  PresentationViewController+Incoming.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit
import AVFoundation
import WebKit
import PDFKit

// MARK: - Incoming Overlay Content

extension PresentationViewController {

    /// Builds the next source inside `transitionOverlayContainer` (underlay stays live).
    func installIncoming(_ source: PresentationSource, generation: Int) {
        switch source.content {
        case .image(let url, let fill, let framing):
            installIncomingImage(
                url: url, fill: fill, framing: framing, generation: generation
            )
        case .video(let url, let isLooping, let isMuted):
            installIncomingVideo(
                url: url,
                isLooping: isLooping,
                isMuted: isMuted,
                startAt: source.videoStartAt,
                autoplay: source.videoAutoplay,
                fill: source.videoFill,
                crossfadesLoop: source.videoCrossfadesLoop,
                generation: generation
            )
        case .screensaver(let url, let crossfade):
            installIncomingScreensaver(
                url: url, crossfade: crossfade, generation: generation
            )
        case .camera:
            installIncomingCamera(generation: generation)
        case .ptzCamera:
            installIncomingPTZCamera(generation: generation)
        case .web(let url):
            installIncomingWeb(url: url, generation: generation)
        case .webVideo(let link):
            installIncomingWebVideo(link, generation: generation)
        case .pdf(let url):
            installIncomingPDF(url: url, generation: generation)
        case .black:
            // Overlay is already black.
            notifyIfCurrent(generation)
        case .countdown:
            installIncomingCountdown(generation: generation)
        case .prompter:
            installIncomingPrompter(generation: generation)
        case .unavailable(let thumbnail, _):
            installIncomingImage(uiImage: thumbnail, generation: generation)
        }
    }

    // MARK: - Image

    private func installIncomingImage(
        url: URL,
        fill: Bool,
        framing: MediaFraming?,
        generation: Int
    ) {
        let imageView = makeIncomingImageView()
        let isLogo = LogoStore.shared.isLogoFileURL(url)
        if framing != nil, !isLogo {
            imageView.contentMode = .scaleAspectFit
        } else {
            imageView.contentMode = fill || isLogo
                ? .scaleAspectFill : .scaleAspectFit
        }

        if url.isFileURL {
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
                    guard let self, generation == self.transitionGeneration else { return }
                    guard let image else {
                        self.keepPreviousContent(generation: generation)
                        return
                    }
                    imageView.image = image
                    self.notifyIfCurrent(generation)
                }
            }
        } else {
            incomingImageRequest = RemoteImageLoader.shared.loadImage(from: url) { [weak self] image in
                guard let self, generation == self.transitionGeneration else { return }
                guard image != nil else {
                    self.keepPreviousContent(generation: generation)
                    return
                }
                if let framing, let image, !isLogo,
                   let crop = framing.resolvedRect(in: image.size) {
                    imageView.image = MediaAspect.framed(image, to: crop) ?? image
                } else {
                    imageView.image = image
                }
                self.notifyIfCurrent(generation)
            }
        }
    }

    private func installIncomingImage(uiImage: UIImage?, generation: Int) {
        let imageView = makeIncomingImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.image = uiImage
        notifyIfCurrent(generation)
    }

    private func makeIncomingImageView() -> UIImageView {
        let host = makeIncomingMediaHost()
        let imageView = UIImageView()
        imageView.clipsToBounds = true
        imageView.backgroundColor = .black
        imageView.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(imageView)
        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: host.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            imageView.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: host.trailingAnchor)
        ])
        incomingImageView = imageView
        layoutIncomingMediaHost()
        return imageView
    }

    // MARK: - Video

    private func installIncomingVideo(
        url: URL,
        isLooping: Bool,
        isMuted: Bool,
        startAt: TimeInterval,
        autoplay: Bool,
        fill: Bool,
        crossfadesLoop: Bool,
        generation: Int
    ) {
        let host = makeIncomingMediaHost()
        configureAudioSession(muted: isMuted)

        let (player, looper) = makePresentationPlayer(
            url: url, isMuted: isMuted, isLooping: isLooping, crossfadesLoop: crossfadesLoop
        )
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = Self.videoGravity(fill: fill)
        host.layer.insertSublayer(layer, at: 0)

        incomingPlayer = player
        incomingPlayerLooper = looper
        incomingPlayerLayer = layer
        layoutIncomingMediaHost()

        if isLooping, looper == nil {
            incomingLoopObserver = makeSeekToZeroLoopObserver(for: player)
        } else if !isLooping {
            incomingLoopObserver = makeVideoEndedObserver(for: player)
        }

        let beginPlayback = { [weak self, weak player] in
            guard let player else { return }
            AirPlayVideoTransport.start(
                player, at: startAt, autoplay: autoplay, url: url
            ) {
                self?.revealIncomingVideoWhenDisplayed(layer, generation: generation)
            }
        }

        if let item = player.currentItem {
            if item.status == .readyToPlay {
                beginPlayback()
            } else {
                incomingVideoReadyObservation = item.observe(\.status, options: [.new]) {
                    [weak self] item, _ in
                    guard item.status == .readyToPlay || item.status == .failed else { return }
                    self?.incomingVideoReadyObservation = nil
                    if item.status == .failed {
                        self?.keepPreviousContent(generation: generation)
                    } else {
                        beginPlayback()
                    }
                }
            }
        } else {
            beginPlayback()
        }
    }

    /// Reveals only after the overlay layer has a decoded frame (not just readyToPlay).
    private func revealIncomingVideoWhenDisplayed(
        _ layer: AVPlayerLayer,
        generation: Int
    ) {
        if layer.isReadyForDisplay {
            notifyIfCurrent(generation)
            return
        }
        incomingLayerReadyObservation = layer.observe(\.isReadyForDisplay, options: [.new]) {
            [weak self] layer, _ in
            guard layer.isReadyForDisplay else { return }
            DispatchQueue.main.async {
                self?.incomingLayerReadyObservation = nil
                self?.notifyIfCurrent(generation)
            }
        }
    }

    // MARK: - Screensaver

    private func installIncomingScreensaver(url: URL, crossfade: Bool, generation: Int) {
        let host = makeIncomingMediaHost()
        let screensaver = SeamlessLoopPlayerView(url: url, crossfadesAtLoop: crossfade)
        screensaver.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(screensaver)
        NSLayoutConstraint.activate([
            screensaver.topAnchor.constraint(equalTo: host.topAnchor),
            screensaver.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            screensaver.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            screensaver.trailingAnchor.constraint(equalTo: host.trailingAnchor)
        ])
        incomingScreensaverView = screensaver
        layoutIncomingMediaHost()
        host.layoutIfNeeded()
        screensaver.onReady = { [weak self] in
            self?.notifyIfCurrent(generation)
        }
        screensaver.play()
    }

    // MARK: - Camera

    /// Still cover only — a second `AVCaptureVideoPreviewLayer` would steal the
    /// session connection from the phone mirror (and later from program).
    private func installIncomingCamera(generation: Int) {
        let host = makeIncomingMediaHost()
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.backgroundColor = .black
        imageView.image = CameraManager.shared.latestSampleImage
            ?? CameraManager.shared.lastFrame
        imageView.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(imageView)
        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: host.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            imageView.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: host.trailingAnchor)
        ])
        incomingImageView = imageView
        layoutIncomingMediaHost()

        let frameView = UIImageView()
        frameView.contentMode = .scaleAspectFit
        frameView.clipsToBounds = true
        frameView.isUserInteractionEnabled = false
        frameView.translatesAutoresizingMaskIntoConstraints = true
        frameView.image = CameraFrameStore.shared.selectedImage
        frameView.isHidden = frameView.image == nil
        transitionOverlayContainer.addSubview(frameView)
        incomingCameraFrameOverlay = frameView
        layoutIncomingCamera()
        notifyIfCurrent(generation)
    }

    // MARK: - Web

    /// Reuses the hidden primary when it already holds `url` (e.g. Live Poll →
    /// photo → Live Poll): no network, and the page keeps its live state. Otherwise
    /// loads a fresh view, which `showWeb` adopts as primary on commit.
    private func installIncomingWeb(url: URL, generation: Int) {
        if let primary = webView, webRequestedURL == url {
            parkedWebTeardown?.cancel()
            parkedWebTeardown = nil
            primary.removeFromSuperview()
            incomingWebView = primary
            transitionOverlayContainer.addSubview(primary)
            layoutIncomingWeb()
            // `hideWeb` parked it at zero bounds; give WebKit a beat to relayout
            // at full size so a Cut does not reveal a stale first frame.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                self?.notifyIfCurrent(generation)
            }
            return
        }

        let view = WKWebView(frame: .zero, configuration: EclipseWebKit.makeConfiguration())
        EclipseWebKit.applyDesktopSite(to: view)
        view.scrollView.showsVerticalScrollIndicator = false
        view.scrollView.showsHorizontalScrollIndicator = false
        view.scrollView.bounces = false
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.isOpaque = false
        view.backgroundColor = .black
        view.scrollView.backgroundColor = .black
        view.isUserInteractionEnabled = false
        view.translatesAutoresizingMaskIntoConstraints = true

        let nav = IncomingWebNavigation(
            onCommit: { [weak self] in
                guard generation == self?.transitionGeneration else { return }
                self?.incomingWebDidCommit = true
            },
            onDone: { [weak self] loaded in
                if loaded {
                    self?.notifyIfCurrent(generation)
                } else {
                    self?.keepPreviousContent(generation: generation)
                }
            }
        )
        view.navigationDelegate = nav
        incomingWebNavigation = nav
        incomingWebView = view
        transitionOverlayContainer.addSubview(view)
        layoutIncomingWeb()
        view.load(URLRequest(url: url))
    }

    /// Loads a YouTube / Vimeo shell into the transition overlay.
    private func installIncomingWebVideo(_ link: WebVideoLink, generation: Int) {
        guard let html = WebVideoShellHTML.document(
                  for: link, fill: ExternalDisplayManager.shared.isLiveWebVideoFill
              ),
              let base = link.shellBaseURL else {
            notifyIfCurrent(generation)
            return
        }

        // Same bridge as the primary surface so adopt keeps transport working.
        let config = WebVideoPlayerBridge.makeConfiguration(handler: self)
        let view = WKWebView(frame: .zero, configuration: config)
        EclipseWebKit.applyDesktopSite(to: view)
        view.scrollView.showsVerticalScrollIndicator = false
        view.scrollView.showsHorizontalScrollIndicator = false
        view.scrollView.bounces = false
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.isOpaque = true
        view.backgroundColor = .black
        view.scrollView.backgroundColor = .black
        view.isUserInteractionEnabled = false
        view.translatesAutoresizingMaskIntoConstraints = true

        let nav = IncomingWebNavigation(
            onDone: { [weak self] loaded in
                guard generation == self?.transitionGeneration else { return }
                if loaded {
                    self?.incomingWebDidFinish = true
                } else {
                    self?.keepPreviousContent(generation: generation)
                }
            }
        )
        view.navigationDelegate = nav
        incomingWebNavigation = nav
        incomingWebView = view
        incomingWebVideoLink = link
        transitionOverlayContainer.addSubview(view)
        layoutIncomingWeb()
        view.loadHTMLString(html, baseURL: base)
    }

    // MARK: - PDF

    private func installIncomingPDF(url: URL, generation: Int) {
        let view = PDFView()
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.autoScales = true
        view.backgroundColor = .black
        view.isUserInteractionEnabled = false
        view.translatesAutoresizingMaskIntoConstraints = true
        incomingPDFView = view
        transitionOverlayContainer.addSubview(view)
        layoutIncomingPDF()

        if let document = PDFDocument(url: url), document.pageCount > 0 {
            view.document = document
            view.autoScales = true
        }
        notifyIfCurrent(generation)
    }

    // MARK: - Layout

    func makeIncomingMediaHost() -> UIView {
        let host = UIView()
        host.backgroundColor = .black
        host.translatesAutoresizingMaskIntoConstraints = true
        transitionOverlayContainer.addSubview(host)
        incomingMediaHost = host
        return host
    }

    func layoutIncomingOverlayContent() {
        layoutIncomingMediaHost()
        layoutIncomingCountdown()
        layoutIncomingPrompter()
        layoutIncomingCamera()
        layoutIncomingWeb()
        layoutIncomingPDF()
    }

    func layoutIncomingMediaHost() {
        guard let host = incomingMediaHost else { return }
        applyRotatedLayout(to: host, in: transitionOverlayContainer, scale: 1)
        incomingPlayerLayer?.frame = host.bounds
    }

    private func layoutIncomingCamera() {
        if let preview = incomingCameraPreview {
            applyRotatedLayout(to: preview, in: transitionOverlayContainer, scale: 1)
            preview.syncDisplayModeOrientation()
        }
        if let frameView = incomingCameraFrameOverlay {
            applyRotatedLayout(to: frameView, in: transitionOverlayContainer, scale: 1)
            transitionOverlayContainer.bringSubviewToFront(frameView)
        }
    }

    /// Re-applies incoming-transition camera rotation to Display Mode.
    func syncIncomingCameraToDisplayModeOrientation() {
        guard incomingCameraPreview != nil else { return }
        layoutIncomingCamera()
    }

    /// Syncs the incoming-transition camera frame when the store changes mid-hold.
    func refreshIncomingCameraFrameOverlay() {
        guard let frameView = incomingCameraFrameOverlay else { return }
        frameView.image = CameraFrameStore.shared.selectedImage
        frameView.isHidden = frameView.image == nil
        layoutIncomingCamera()
    }

    private func layoutIncomingWeb() {
        guard let web = incomingWebView else { return }
        let isShell: Bool
        if case .webVideo = pendingTransitionSource?.content {
            isShell = true
        } else {
            isShell = false
        }
        Self.applyWebLayout(
            to: web,
            in: transitionOverlayContainer,
            pageURL: web.url,
            isWebVideoShell: isShell
        )
    }

    private func layoutIncomingPDF() {
        guard let pdf = incomingPDFView else { return }
        applyRotatedLayout(to: pdf, in: transitionOverlayContainer, scale: 1)
        pdf.autoScales = true
    }

    func notifyIfCurrent(_ generation: Int) {
        guard generation == transitionGeneration else { return }
        notifyContentReadyForTransition()
    }
}

// MARK: - Incoming Web Navigation

/// Tiny delegate so overlay WKWebView can signal first paint without fighting the
/// primary web view's navigation delegate.
private final class IncomingWebNavigation: NSObject, WKNavigationDelegate {
    private let onCommit: () -> Void
    /// False when there is no page to show.
    private let onDone: (Bool) -> Void
    private var didSignal = false

    init(onCommit: @escaping () -> Void = {}, onDone: @escaping (Bool) -> Void) {
        self.onCommit = onCommit
        self.onDone = onDone
    }

    private func signal(_ loaded: Bool) {
        guard !didSignal else { return }
        didSignal = true
        onDone(loaded)
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        onCommit()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        signal(true)
    }

    func webView(
        _ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error
    ) {
        // The page had started drawing, so there is something to show.
        signal(true)
    }

    func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: Error
    ) {
        // A redirect cancels the load before it; that is not a failure.
        guard (error as NSError).code != NSURLErrorCancelled else { return }
        signal(false)
    }
}
