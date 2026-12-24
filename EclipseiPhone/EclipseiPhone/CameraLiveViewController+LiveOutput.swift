//
//  CameraLiveViewController+LiveOutput.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Live Output Thumbnail (what's on AirPlay while previewing)

extension CameraLiveViewController {

    /// Adds the program thumb (called from `viewDidLoad`).
    func setupLiveOutputThumb() {
        view.addSubview(liveOutputThumbView)
    }

    /// The "what's live" card shows while AirPlay is connected (including camera
    /// live), and also with no TV when something is live on the phone itself
    /// (Practice Mode, or an Apple TV link): whatever was live when the camera
    /// opened is the first card, not a gap.
    static func showsLiveOutputThumb(isConnected: Bool, hasLiveSource: Bool = false) -> Bool {
        isConnected || hasLiveSource
    }

    /// What was live as the camera opened, unless that was the camera itself.
    /// The first card goes back to it.
    var returnLiveSource: PresentationSource? {
        guard let entry = entryLiveSource, entry.content != .camera else { return nil }
        return entry
    }

    /// True while the camera (or a still it parked) holds the TV and there is an
    /// earlier item to go back to: the first card then shows that item, without the
    /// blue outline, and a tap puts it back on the TV (owner's call 2026-11-26).
    var canReturnToEntryLive: Bool {
        ExternalDisplayManager.shared.isCameraModeActive && returnLiveSource != nil
    }

    /// True while a Background / Quick Change still holds the TV and the camera has
    /// no earlier item to go back to: the first card is then the camera, without
    /// blue (the still's own tile is the blue one), and a tap returns to the camera.
    var showsCameraBehindStill: Bool {
        ExternalDisplayManager.shared.isCameraParkedOnStill && !canReturnToEntryLive
    }

    /// First-card tap: back to the earlier item, or back from a still to the camera.
    func handleLiveOutputCardTap() {
        if showsCameraBehindStill {
            Haptics.impactMedium()
            ExternalDisplayManager.shared.resumeCameraFromStillPark()
            refreshLiveChrome()
            startAlwaysLiveRecordingIfNeeded()
        } else {
            returnToEntryLive()
        }
    }

    /// Which bookmark or document owns `source` right now, so a website or PDF can
    /// be put back as that same card. Read as the camera opens, before the camera
    /// takes over and the owner is cleared.
    static func liveOwnerId(for source: PresentationSource?) -> UUID? {
        let mgr = ExternalDisplayManager.shared
        switch source?.content {
        case .web: return mgr.liveWebPageId
        case .webVideo: return mgr.liveWebVideoPageId
        case .pdf: return mgr.livePDFDocumentId
        case .video: return mgr.liveWebVideoPageId
        default: return nil
        }
    }

    /// Puts what was live as the camera opened back on the TV. This screen stays
    /// open on the camera preview (owner's call 2026-12-22; it used to close), so
    /// a tap on the picture puts the camera live again.
    func returnToEntryLive() {
        guard canReturnToEntryLive, let source = returnLiveSource else { return }
        Haptics.impactMedium()
        let mgr = ExternalDisplayManager.shared
        // The camera's end notice comes while the switch below runs; it must not
        // close this screen.
        keepsOpenWhenCameraEnds = true
        defer {
            keepsOpenWhenCameraEnds = false
            refreshLiveChrome()
        }
        switch source.content {
        case .web(let url):
            mgr.presentWeb(url, pageId: entryLiveOwnerId)
        case .webVideo(let link):
            mgr.presentWebVideo(link, pageId: entryLiveOwnerId)
        case .pdf(let url):
            mgr.presentPDF(url, documentId: entryLiveOwnerId)
        case .countdown:
            mgr.presentCountdown()
        case .prompter:
            mgr.presentPrompter()
        case .ptzCamera:
            mgr.presentPTZCamera()
        default:
            mgr.present(source)
        }
    }

    /// What the first card shows: the earlier item while the camera holds the TV,
    /// else what the audience sees (the AirPlay picture, or the Show's live card).
    var liveOutputSource: PresentationSource? {
        let mgr = ExternalDisplayManager.shared
        if canReturnToEntryLive { return returnLiveSource }
        if showsCameraBehindStill { return .camera }
        if let presented = mgr.presentedSource { return presented }
        if mgr.isCameraModeActive { return .camera }
        // The Show screen stops answering once this screen covers it, so fall back
        // to what it said was live as the camera opened.
        return mgr.currentSourceProvider?() ?? entryLiveSource
    }

    /// Whether the "what's live" card has anything to show.
    var showsLiveOutputCard: Bool {
        Self.showsLiveOutputThumb(
            isConnected: ExternalDisplayManager.shared.isConnected,
            hasLiveSource: liveOutputSource != nil
        )
    }

    /// Places the program thumb at the bottom-leading corner of the panel.
    func layoutLiveOutputThumb(panel: CGRect) {
        let shouldShow = showsLiveOutputCard
        liveOutputThumbView.isHidden = !shouldShow
        guard shouldShow else { return }

        let short = Self.alternateStillThumbShortSide
        let aspect = ExternalOutputSettings.outputAspectRatio
        let width = aspect >= 1 ? short * aspect : short
        let height = width / aspect
        let inset = cameraThumbEdgeInset(panel: panel)
        liveOutputThumbView.frame = CGRect(
            x: panel.minX + inset,
            y: panel.maxY - inset - height,
            width: width,
            height: height
        )
        refreshLiveOutputAppearance()
        view.bringSubviewToFront(liveOutputThumbView)
    }

    /// Loads art for the current AirPlay source into the in-panel program thumb.
    func refreshLiveOutputAppearance() {
        configureLiveOutputThumb(liveOutputThumbView)
    }

    /// Loads art for the current AirPlay source into any program thumb
    /// (the in-panel monitor or a stacked-grid tile).
    func configureLiveOutputThumb(_ thumb: CameraLiveOutputThumbView) {
        let returning = canReturnToEntryLive
        let behindStill = showsCameraBehindStill
        thumb.setOnAir(!returning && !behindStill)
        guard let source = liveOutputSource else {
            thumb.configure(image: nil, symbol: nil, fill: .black)
            return
        }
        let art = liveOutputArt(for: source, ownerId: returning ? entryLiveOwnerId : nil)
        thumb.configure(
            image: art.image,
            symbol: art.symbol,
            fill: art.fill,
            title: art.title
        )
        if returning || behindStill {
            thumb.accessibilityLabel = "Back to \(art.title)"
        }
    }

    // MARK: - Art

    private struct LiveOutputArt {
        let image: UIImage?
        let symbol: String
        let fill: UIColor
        let title: String
    }

    /// Still / icon for a presentation source, preferring cached library thumbs.
    private func liveOutputArt(
        for source: PresentationSource,
        ownerId: UUID? = nil
    ) -> LiveOutputArt {
        let dim = UIColor.mediaPlaceholder
        switch source.content {
        case .camera:
            // The camera icon, as on the Show's Camera card: the picture is right above.
            return LiveOutputArt(
                image: nil,
                symbol: "camera.fill",
                fill: dim,
                title: "Camera"
            )
        case .ptzCamera:
            return LiveOutputArt(image: nil, symbol: "web.camera", fill: dim, title: "PTZ Camera")
        case .black:
            return LiveOutputArt(
                image: nil, symbol: "moon.fill", fill: .black, title: "Blackout"
            )
        case .prompter:
            return LiveOutputArt(image: nil, symbol: ThumbnailTypeIcon.prompter.systemName, fill: dim, title: "Prompter")
        case .countdown:
            return LiveOutputArt(
                image: nil,
                symbol: "timer",
                fill: dim,
                title: CountdownController.shared.displayString
            )
        case .unavailable(let thumb, _):
            return LiveOutputArt(
                image: thumb, symbol: "photo", fill: dim, title: "Unavailable"
            )
        case .screensaver:
            return LiveOutputArt(
                image: ScreensaverStore.poster,
                symbol: "sparkles.tv",
                fill: dim,
                title: "Screensaver"
            )
        case .web:
            let id = ownerId ?? ExternalDisplayManager.shared.liveWebPageId
            let page = id.flatMap { WebPageStore.shared.page(id: $0) }
            return LiveOutputArt(
                image: id.flatMap { WebThumbnailStore.shared.image(for: $0) },
                symbol: ThumbnailTypeIcon.website.systemName,
                fill: dim,
                title: page?.title ?? "Website"
            )
        case .webVideo:
            let id = ownerId ?? ExternalDisplayManager.shared.liveWebVideoPageId
            let page = id.flatMap { WebPageStore.shared.page(id: $0) }
            return LiveOutputArt(
                image: id.flatMap { WebThumbnailStore.shared.image(for: $0) },
                symbol: "play.rectangle.fill",
                fill: dim,
                title: page?.title ?? "Video"
            )
        case .pdf:
            let id = ownerId ?? ExternalDisplayManager.shared.livePDFDocumentId
            let doc = PDFStore.shared.documents.first { $0.id == id }
            return LiveOutputArt(
                image: id.flatMap { PDFThumbnailStore.shared.image(for: $0) },
                symbol: ThumbnailTypeIcon.pdf.systemName,
                fill: dim,
                title: doc?.title ?? "PDF"
            )
        case .image(let url, _, _):
            return LiveOutputArt(
                image: stillFromPresentationURL(url),
                symbol: "photo",
                fill: dim,
                title: imageOutputTitle(for: url)
            )
        case .video(let url, _, _):
            return LiveOutputArt(
                image: stillFromPresentationURL(url),
                symbol: "film",
                fill: dim,
                title: "Video"
            )
        }
    }

    /// Library thumb, in-memory Background / Screensaver, or a downscaled file still.
    private func stillFromPresentationURL(_ url: URL) -> UIImage? {
        let id = url.deletingPathExtension().lastPathComponent
        if let thumb = TVLibraryStore.shared.thumbnail(for: id) {
            return thumb
        }
        if let logoURL = LogoStore.shared.fileURL,
           url.standardizedFileURL == logoURL.standardizedFileURL {
            return LogoStore.shared.image
        }
        if let ss = ScreensaverStore.presentationSource,
           case .image(let ssURL, _, _) = ss.content,
           url.standardizedFileURL == ssURL.standardizedFileURL {
            return ScreensaverStore.poster
        }
        // Kept: the cards are redrawn on every chrome refresh, and reading and
        // shrinking a full-size photo each time held the main thread.
        let key = url.path as NSString
        if let cached = Self.programStillCache.object(forKey: key) { return cached }
        guard url.isFileURL,
              let image = UIImage(contentsOfFile: url.path) else { return nil }
        let side = Self.alternateStillThumbShortSide * 3
        let small = image.preparingThumbnail(of: CGSize(width: side, height: side))
            ?? image
        Self.programStillCache.setObject(small, forKey: key)
        return small
    }

    /// Small stills for the "what's live" card, by file path.
    private static let programStillCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 8
        return cache
    }()

    /// Distinguishes Background from a library still when the URL is a logo file.
    private func imageOutputTitle(for url: URL) -> String {
        if let logoURL = LogoStore.shared.fileURL,
           url.standardizedFileURL == logoURL.standardizedFileURL {
            return "Background"
        }
        if let ss = ScreensaverStore.presentationSource,
           case .image(let ssURL, _, _) = ss.content,
           url.standardizedFileURL == ssURL.standardizedFileURL {
            return "Screensaver"
        }
        return "Photo"
    }
}

// MARK: - Thumb View

/// Compact program monitor: still or symbol, plus a LIVE caption.
final class CameraLiveOutputThumbView: UIView {

    private let imageView: UIImageView = {
        let view = UIImageView()
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()

    private let symbolView: UIImageView = {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        view.tintColor = UIColor.white.withAlphaComponent(0.7)
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()

    private let badge: UILabel = {
        let label = UILabel()
        label.text = "LIVE"
        label.font = .systemFont(ofSize: 11, weight: .bold)
        label.textColor = .white
        label.textAlignment = .center
        label.backgroundColor = .liveStroke
        label.layer.cornerRadius = 3
        label.layer.masksToBounds = true
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        layer.cornerRadius = 10
        layer.borderWidth = 2
        layer.borderColor = UIColor.liveStroke.cgColor
        backgroundColor = .mediaPlaceholder
        isUserInteractionEnabled = false
        isHidden = true
        translatesAutoresizingMaskIntoConstraints = true
        addSubview(imageView)
        addSubview(symbolView)
        addSubview(badge)
        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: topAnchor),
            imageView.bottomAnchor.constraint(equalTo: bottomAnchor),
            imageView.leadingAnchor.constraint(equalTo: leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: trailingAnchor),
            symbolView.centerXAnchor.constraint(equalTo: centerXAnchor),
            symbolView.centerYAnchor.constraint(equalTo: centerYAnchor),
            symbolWidth, symbolHeight,
            badgeLeading, badgeTop, badgeWidth, badgeHeight
        ])
    }

    private lazy var symbolWidth = symbolView.widthAnchor.constraint(equalToConstant: 18)
    private lazy var symbolHeight = symbolView.heightAnchor.constraint(equalToConstant: 18)

    private lazy var badgeLeading = badge.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4)
    private lazy var badgeTop = badge.topAnchor.constraint(equalTo: topAnchor, constant: 4)
    private lazy var badgeWidth = badge.widthAnchor.constraint(equalToConstant: 28)
    private lazy var badgeHeight = badge.heightAnchor.constraint(equalToConstant: 12)

    /// Badge metrics for a card `width` points wide: the small ribbon thumb keeps
    /// the compact badge, a grid-sized card gets one that reads at a glance and
    /// sits clear of the rounded corner.
    static func badgeMetrics(forWidth width: CGFloat)
        -> (inset: CGFloat, size: CGSize, fontSize: CGFloat, corner: CGFloat) {
        width >= 120
            ? (10, CGSize(width: 46, height: 22), 13, 6)
            : (4, CGSize(width: 28, height: 12), 11, 3)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let symbolSide: CGFloat = bounds.width >= 120 ? 30 : 18
        if symbolWidth.constant != symbolSide {
            symbolWidth.constant = symbolSide
            symbolHeight.constant = symbolSide
        }
        let metrics = Self.badgeMetrics(forWidth: bounds.width)
        guard badgeWidth.constant != metrics.size.width else { return }
        badgeLeading.constant = metrics.inset
        badgeTop.constant = metrics.inset
        badgeWidth.constant = metrics.size.width
        badgeHeight.constant = metrics.size.height
        badge.font = .systemFont(ofSize: metrics.fontSize, weight: .bold)
        badge.layer.cornerRadius = metrics.corner
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// On the TV now: blue outline and LIVE badge. Off it (the earlier item while
    /// the camera is live): a plain hairline, no badge.
    func setOnAir(_ onAir: Bool) {
        badge.isHidden = !onAir
        layer.borderColor = onAir
            ? UIColor.liveStroke.cgColor
            : UIColor.white.withAlphaComponent(0.25).cgColor
        layer.borderWidth = onAir ? 2 : 1
    }

    /// Updates still, fallback symbol, and VoiceOver for the current program.
    func configure(image: UIImage?, symbol: String?, fill: UIColor, title: String = "") {
        imageView.image = image
        imageView.isHidden = image == nil
        if let symbol {
            let config = UIImage.SymbolConfiguration(pointSize: 28, weight: .semibold)
            symbolView.image = UIImage(systemName: symbol, withConfiguration: config)
        } else {
            symbolView.image = nil
        }
        symbolView.isHidden = image != nil
        backgroundColor = fill
        accessibilityLabel = "On AirPlay"
        accessibilityValue = title
    }
}
