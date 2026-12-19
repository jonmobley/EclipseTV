//
//  LiveHeaderView.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

// LiveHeaderView.swift
import AVFoundation
import UIKit

/// Large hero banner pinned to the top of the Library screen showing whatever is
/// currently live on the Apple TV / AirPlay. Practice Mode and a phone-hosted
/// Live Poll also own it with no display attached, in which case it carries no
/// LIVE badge — see `LiveOutputRouting.showsHeroLiveBadge`. Hidden on Home and
/// on a Show with no destination. When nothing is live it falls back to a neutral
/// placeholder so the layout stays fixed while the grid scrolls beneath it.
final class LiveHeaderView: UIView {

    // MARK: - Subviews

    let imageView = UIImageView()
    let placeholderIcon = UIImageView()
    let gradientLayer = CAGradientLayer()
    let liveBadge = PaddedLabel()
    let titleLabel = UILabel()
    let subtitleLabel = UILabel()
    /// Large remaining-time clock while Countdown owns the hero.
    let countdownClockLabel = UILabel()
    /// Script lines for a live Prompter (installed on first use).
    let prompterLinesView = PrompterHeroLinesView()

    /// Remote transport controls, shown only when the live item is a video.
    let controls = PlaybackControlsView()
    /// Template cards and media overlays over the live preview (below chrome).
    let liveOverlayHost = LiveOverlayHostView()

    /// Host for a warm `WKWebView` when a website is live (in-app preview).
    var webPreviewHost: UIView?
    /// Whether the live website in the hero may be scrolled and pinched (the TV
    /// follows). Set by the host controller; see `LiveHeaderView+WebPreview`.
    var allowsWebPreviewInteraction = false {
        didSet {
            guard allowsWebPreviewInteraction != oldValue else { return }
            applyWebPreviewInteraction()
            applyInteractionForPresentation()
        }
    }
    /// Sends the hero page's scroll and zoom to the TV.
    let webPreviewSync = HeroWebViewportSync()
    /// Page id currently attached to `webPreviewHost`, if any.
    var webPreviewPageId: UUID?
    /// Interactive live PDF in the hero (`LiveHeaderView+PDFPreview`).
    var pdfPreviewHost: UIView?
    var pdfPreviewPanel: UIView?
    var pdfPreviewDriver: PDFReaderDriver?
    var pdfOptionsBar: PDFViewOptionsBar?
    var pdfResignObserver: NSObjectProtocol?
    /// In-hero muted Screensaver loop (phone preview; external has its own player).
    var screensaverPreview: SeamlessLoopPlayerView?
    /// In-hero still or muted loop behind the countdown clock.
    var countdownBackground: CountdownBackgroundView?
    /// When the hero stops waiting on a countdown background and shows the clock
    /// anyway. Nil once the background is on screen or gone.
    var countdownBackgroundDeadline: Date?
    /// In-hero library video (phone-only live; cleared when AirPlay owns playback).
    var libraryVideoHost: UIView?
    var libraryVideoPlayer: AVPlayer?
    var libraryVideoLayer: AVPlayerLayer?
    var libraryVideoItemId: String?
    /// YouTube / Vimeo embed in the library video's slot (`LiveHeaderView+WebVideo`).
    var webVideoPlayer: WebVideoHeroPlayer?
    var libraryVideoIsLooping = false
    /// The hero's library video plays its cross-faded loop.
    var libraryVideoBlendsLoop = false
    var libraryVideoEndObserver: NSObjectProtocol?
    var libraryVideoTimeObserver: Any?
    /// Top-trailing control that opens the hero's fullscreen surface.
    /// Installed by `syncExpandControl()`; see `LiveHeaderView+Expand`.
    var heroExpandButton: UIButton?
    /// Toggles the live slide ribbon while a Slideshow owns the hero.
    var slideshowRibbonButton: UIButton?
    /// Circular Fit / Fill shortcut while a still or slideshow owns the hero.
    var screenFitButton: UIButton?
    /// Seconds-left ring while a slideshow's Autoplay is counting down.
    var slideshowCountdownRing: SlideshowCountdownRingView?
    /// Ring's trailing pin; shifts left to clear the Fit / Fill circle.
    var slideshowCountdownTrailing: NSLayoutConstraint?
    /// Circular front / back shortcut while the live camera owns the hero.
    var cameraFlipButton: UIButton?
    /// Bottom-leading Take Photo / Record pair while the live camera owns the hero.
    var cameraCaptureStack: UIStackView?
    /// Top-centre recording time while a movie is rolling from the live camera hero.
    var cameraRecordingPill: UIView?
    var cameraRecordingLabel: UILabel?
    var cameraRecordingTick: Timer?
    /// Left/right swipes that browse slides or the Show's stills from the hero.
    /// Exposed so the Library↔Music pager can be told to yield to them.
    var browseSwipeRecognizers: [UISwipeGestureRecognizer] = []
    /// Host for the live camera frame-tap mirror (AirPlay keeps the hardware layer).
    var cameraPreviewHost: UIView?
    /// In-hero live camera, fed by `CameraManager`'s frame tap.
    var cameraPreview: CameraMirrorView?
    /// The selected camera frame over the hero camera, fitted like the TV overlay.
    var cameraFrameOverlay: UIImageView?
    /// What a pinch or drag on the expanded hero adjusts, if anything. Set by the
    /// host controller; see `LiveHeaderView+DirectAdjust`.
    var directAdjustTarget: DirectAdjustTarget? {
        didSet {
            guard directAdjustTarget != oldValue else { return }
            applyInteractionForPresentation()
        }
    }
    /// Unframed source of the still on the hero, for re-cropping under a pinch.
    var directAdjustStill: (id: String, image: UIImage)?
    /// Pinch / drag progress while a direct adjustment is under way.
    var directAdjustSession: DirectAdjustSession?
    /// One-finger drag that moves the countdown clock or a zoomed still.
    var directAdjustPan: UIPanGestureRecognizer?
    /// Pinch that sizes the countdown clock or zooms a still.
    var directAdjustPinch: UIPinchGestureRecognizer?
    /// Live layout while the countdown clock is pinched or dragged; `isFinal` on lift.
    var onAdjustCountdown: ((_ id: UUID, _ layout: CountdownClockLayout, _ isFinal: Bool) -> Void)?
    /// Whether a live overlay on the hero may be dragged / pinched. Set by the
    /// host controller; see `LiveHeaderView+OverlayAdjust`.
    var allowsOverlayAdjust = false {
        didSet {
            guard allowsOverlayAdjust != oldValue else { return }
            if !allowsOverlayAdjust { cancelOverlayAdjust() }
            applyInteractionForPresentation()
        }
    }
    /// Overlay drag / pinch progress, from the first finger down to the last up.
    var overlayAdjustSession: OverlayAdjustSession?
    /// One-finger drag that moves a live overlay.
    var overlayAdjustPan: UIPanGestureRecognizer?
    /// Pinch that resizes a live overlay.
    var overlayAdjustPinch: UIPinchGestureRecognizer?
    /// Pinch centre and finger count last frame, so moving the fingers (or the
    /// one left after a lift) also moves the overlay.
    var overlayAdjustPinchLocation: (point: CGPoint, touches: Int)?
    /// The overlay as the fingers have it; `isFinal` once they lift (save it).
    var onAdjustOverlay: ((_ overlay: RenderedOverlay, _ isFinal: Bool) -> Void)?
    /// What to save once the fingers lift from a pinched or dragged still.
    var onAdjustStill: ((_ id: String, _ outcome: StillFramingGesture.Outcome) -> Void)?

    /// Identity of the last applied live content; used to skip no-op crossfades.
    private var presentedContentKey: String?
    /// In-flight dissolve overlay (removed when the next transition starts).
    private var transitionSnapshot: UIView?
    /// Whether playback transport should show when not in compact presentation.
    var wantsPlaybackControls = false
    /// Phone-played video only: transport and expand control are tucked away, like
    /// a video player's chrome. Owned by `LiveHeaderView+TransportAutoHide`.
    var isTransportChromeTucked = false
    /// One-row transport the host docks under the picture. While the hero plays
    /// the video itself it takes over from `controls`, so nothing covers the
    /// picture. See `LiveHeaderView+DetachedTransport`.
    weak var detachedTransport: PlaybackControlsView? {
        didSet {
            wireDetachedTransport()
            detachedTransport?.scrubPreviewURL = scrubPreviewURL
        }
    }
    /// File of the library video the hero is showing, so the scrubber can show a
    /// preview picture while it is dragged. Nil for everything else.
    var scrubPreviewURL: URL? {
        didSet {
            controls.scrubPreviewURL = scrubPreviewURL
            detachedTransport?.scrubPreviewURL = scrubPreviewURL
        }
    }
    /// Set by `configure(with:)` just before `applyContent`, which takes it; any
    /// other content leaves it nil and so switches the preview off.
    var pendingScrubPreviewURL: URL?
    /// Host's verdict on whether the docked row fits under the hero. When it
    /// does not (a narrow Vertical hero), `controls` stay on the picture.
    var detachedTransportHasRoom = true {
        didSet {
            guard detachedTransportHasRoom != oldValue else { return }
            applyCollapseChrome()
        }
    }
    /// The hero started or stopped wanting the docked row; the host re-lays-out.
    var onDetachedTransportNeedChange: (() -> Void)?
    /// Last need reported through `onDetachedTransportNeedChange`.
    var reportedDetachedTransportNeed = false
    /// Tucks the transport a few seconds into playback. See `+TransportAutoHide`.
    var transportAutoHideTimer: Timer?
    /// Compact presentation progress (0 = full hero, 1 = tucked mini preview).
    /// Owned by `applyCollapse(progress:scale:)`. The open Show's hero stays at 0;
    /// foreign-Show live uses 1 on its own mini view.
    var collapseProgress: CGFloat = 0
    /// Uniform transform scale the host controller currently applies to this view.
    var collapseScale: CGFloat = 1
    /// When true, amber stroke (and LOCKED SCREEN badge) mark locked live output.
    /// Read by collapse chrome so content updates don't wipe the thicker lock stroke.
    private(set) var isOutputLocked = false
    /// Blackout is holding the screen: the picture dims and the badge reads
    /// BLACK SCREEN (or WHITE SCREEN), as on the Mac.
    private(set) var isBlackoutHold = false
    /// Colour Blackout puts up, which names the badge.
    private(set) var blackoutKind: OutputBlankKind = .black
    /// Freeze holds the audience screen still: the badge reads FREEZE FRAME.
    private(set) var isOutputFrozen = false
    /// Shade over the held picture while Blackout is on (never takes touches).
    var blackoutDimView: UIView?
    /// "Up Next: …" beside the badge while Blackout has a cue.
    var blackoutUpNextLabel: PaddedLabel?
    /// A tapped tile is showing here on the phone only (Lock / Blackout): the badge
    /// reads PREVIEW and Back to Live sits beside it.
    /// Owned by `setPhonePreview(_:returnTitle:)`.
    var isPhonePreview = false
    /// "Back to Live" / "Back to Blackout" beside the PREVIEW badge.
    var phonePreviewReturnButton: UIButton?
    /// Back to Live: drop the phone preview and show program again.
    var onReturnFromPhonePreview: (() -> Void)?

    /// True once the hero reads as a trailing mini preview rather than a full hero.
    var isCompactPresentation: Bool { collapseProgress > 0.5 }

    /// Forwarded from the transport controls (play/pause, skip ±10s, absolute seek).
    var onTogglePlayPause: (() -> Void)?
    var onSkip: ((Double) -> Void)?
    var onSeek: ((Double) -> Void)?
    /// Fullscreen Preview for phone-local library media.
    var onRequestFullscreen: (() -> Void)?
    /// Opens the Live Poll host CONTROLS sheet from the expanded hero.
    var onRequestHostController: (() -> Void)?
    /// Opens the Camera live controller from the expanded hero.
    var onRequestCameraController: (() -> Void)?
    /// Opens the phone browser / PDF reader for the live website or PDF from the
    /// expanded hero.
    var onRequestOverlayController: (() -> Void)?
    /// Swipe on the hero while a Slideshow is live: `+1` next, `-1` previous.
    var onSlideshowSwipe: ((Int) -> Void)?
    /// Swipe on the hero while a Show still is live: `+1` next, `-1` previous.
    var onLibraryBrowse: ((Int) -> Void)?
    /// Hides or shows the active Slideshow's ribbon for this session, from the hero.
    var onToggleSlideshowRibbon: (() -> Void)?
    /// Toggles Fit / Fill for the live still or slideshow from the hero.
    var onToggleScreenFit: (() -> Void)?
    /// Switches the live camera between the front and back lenses from the hero.
    var onFlipCamera: (() -> Void)?
    /// Hero Take Photo while the live camera owns the hero.
    var onCameraTakePhoto: (() -> Void)?
    /// Hero Record / Stop while the live camera owns the hero.
    var onCameraToggleRecording: (() -> Void)?
    /// When true, the expanded hero accepts left/right swipes (and stays tappable).
    var allowsSlideshowBrowse = false {
        didSet {
            guard allowsSlideshowBrowse != oldValue else { return }
            applyInteractionForPresentation()
        }
    }
    /// When true, hero swipes take live output to the previous / next Show still.
    /// Ignored while `allowsSlideshowBrowse` is set — a running Slideshow owns
    /// the gesture.
    var allowsLibraryBrowse = false {
        didSet {
            guard allowsLibraryBrowse != oldValue else { return }
            applyInteractionForPresentation()
        }
    }
    /// When true, tapping the expanded hero requests fullscreen Preview (phone-live stills).
    var allowsFullscreenTap = false {
        didSet {
            guard allowsFullscreenTap != oldValue else { return }
            applyInteractionForPresentation()
        }
    }
    /// When true, tapping the expanded Live Poll hero opens host CONTROLS.
    var allowsHostControllerTap = false {
        didSet {
            guard allowsHostControllerTap != oldValue else { return }
            applyInteractionForPresentation()
        }
    }
    /// When true, tapping the expanded Camera hero opens the camera controller.
    var allowsCameraControllerTap = false {
        didSet {
            guard allowsCameraControllerTap != oldValue else { return }
            applyInteractionForPresentation()
        }
    }
    /// When true, tapping the expanded website / PDF hero opens the phone controller
    /// (browser or reader) that drives the live page.
    var allowsOverlayControllerTap = false {
        didSet {
            guard allowsOverlayControllerTap != oldValue else { return }
            applyInteractionForPresentation()
        }
    }
    /// When true, the in-hero library video offers fullscreen Preview.
    ///
    /// Separate from `allowsFullscreenTap` because that hero's body tap shows or
    /// hides the transport — only the expand control opens Preview there.
    /// Owned by `showLibraryVideoPreview` / `clearLibraryVideoPreview`.
    var allowsLibraryVideoFullscreen = false {
        didSet {
            guard allowsLibraryVideoFullscreen != oldValue else { return }
            applyInteractionForPresentation()
        }
    }

    /// Clears every tap-to-open affordance so a previous live kind cannot claim the
    /// tap after the hero moves on to different content.
    func resetTapAffordances() {
        allowsFullscreenTap = false
        allowsHostControllerTap = false
        allowsCameraControllerTap = false
        allowsOverlayControllerTap = false
    }

    // MARK: - Init

    override init(frame: CGRect) {
        super.init(frame: frame)
        // Before inner Auto Layout: a 0-width TAMIC mask fights 14/40pt insets
        // and dumps unsatisfiable-constraint logs at construction.
        translatesAutoresizingMaskIntoConstraints = false
        setupViews()
        installHeroBrowseGestures()
        installDirectAdjustGestures()
        installOverlayAdjustGestures()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Setup

    private func setupViews() {
        backgroundColor = .secondarySystemBackground
        layer.cornerRadius = CornerRadii.card
        layer.masksToBounds = true
        // Thin outline so Black / dark live content doesn't blend into the screen.
        applyOutputLockChrome()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) {
            (view: Self, _: UITraitCollection) in
            view.applyOutputLockChrome()
        }

        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(imageView)

        placeholderIcon.tintColor = .tertiaryLabel
        placeholderIcon.contentMode = .scaleAspectFit
        placeholderIcon.image = UIImage(systemName: "tv")
        placeholderIcon.translatesAutoresizingMaskIntoConstraints = false
        addSubview(placeholderIcon)

        gradientLayer.colors = [UIColor.clear.cgColor, UIColor.black.withAlphaComponent(0.65).cgColor]
        gradientLayer.locations = [0.45, 1.0]
        layer.addSublayer(gradientLayer)

        let liveBadgeBase = UIFont.systemFont(ofSize: 13, weight: .bold)
        liveBadge.font = UIFontMetrics(forTextStyle: .caption1).scaledFont(for: liveBadgeBase)
        liveBadge.adjustsFontForContentSizeCategory = true
        liveBadge.textColor = .white
        liveBadge.text = "LIVE"
        liveBadge.layer.cornerRadius = 6
        liveBadge.layer.masksToBounds = true
        liveBadge.translatesAutoresizingMaskIntoConstraints = false
        addSubview(liveBadge)

        let titleBase = UIFont.systemFont(ofSize: 20, weight: .bold)
        titleLabel.font = UIFontMetrics(forTextStyle: .title3).scaledFont(for: titleBase)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = .white
        titleLabel.numberOfLines = 2
        titleLabel.lineBreakMode = .byWordWrapping
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        countdownClockLabel.font = .monospacedDigitSystemFont(ofSize: 56, weight: .semibold)
        countdownClockLabel.textColor = .white
        countdownClockLabel.textAlignment = .center
        countdownClockLabel.adjustsFontSizeToFitWidth = true
        countdownClockLabel.minimumScaleFactor = 0.6
        countdownClockLabel.numberOfLines = 1
        countdownClockLabel.isHidden = true
        countdownClockLabel.translatesAutoresizingMaskIntoConstraints = true
        addSubview(countdownClockLabel)

        let subtitleBase = UIFont.systemFont(ofSize: 13, weight: .semibold)
        subtitleLabel.font = UIFontMetrics(forTextStyle: .footnote).scaledFont(for: subtitleBase)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = UIColor.white.withAlphaComponent(0.85)
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(subtitleLabel)

        // No tap-to-open-options on the banner; only the transport controls are interactive.
        controls.translatesAutoresizingMaskIntoConstraints = false
        controls.isHidden = true
        controls.onTogglePlayPause = { [weak self] in self?.onTogglePlayPause?() }
        controls.onSkip = { [weak self] delta in self?.onSkip?(delta) }
        controls.onSeek = { [weak self] position in self?.onSeek?(position) }
        controls.onUserActivity = { [weak self] in
            guard let self, self.transportAutoHides else { return }
            self.scheduleTransportAutoHide()
        }
        addSubview(controls)
        installLiveOverlayHost()

        let fullscreenTap = UITapGestureRecognizer(
            target: self,
            action: #selector(handleFullscreenContentTap)
        )
        fullscreenTap.delegate = self
        addGestureRecognizer(fullscreenTap)

        NSLayoutConstraint.activate([
            controls.leadingAnchor.constraint(equalTo: leadingAnchor),
            controls.trailingAnchor.constraint(equalTo: trailingAnchor),
            controls.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: topAnchor),
            imageView.bottomAnchor.constraint(equalTo: bottomAnchor),
            imageView.leadingAnchor.constraint(equalTo: leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: trailingAnchor),

            placeholderIcon.centerXAnchor.constraint(equalTo: centerXAnchor),
            placeholderIcon.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -14),
            placeholderIcon.widthAnchor.constraint(equalToConstant: 52),
            placeholderIcon.heightAnchor.constraint(equalToConstant: 52),

            liveBadge.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            liveBadge.topAnchor.constraint(equalTo: topAnchor, constant: 14),

            titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            titleLabel.topAnchor.constraint(equalTo: placeholderIcon.bottomAnchor, constant: 10),
            Self.flexible(
                titleLabel.leadingAnchor.constraint(
                    greaterThanOrEqualTo: leadingAnchor, constant: 14
                )
            ),
            Self.flexible(
                titleLabel.trailingAnchor.constraint(
                    lessThanOrEqualTo: trailingAnchor, constant: -14
                )
            ),
            Self.flexible(
                subtitleLabel.leadingAnchor.constraint(
                    equalTo: leadingAnchor, constant: 14
                )
            ),
            Self.flexible(
                subtitleLabel.trailingAnchor.constraint(
                    equalTo: trailingAnchor, constant: -14
                )
            ),
            subtitleLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14)
        ])
    }

    /// Insets that need width; yield when the hero is still 0pt at launch.
    private static func flexible(_ constraint: NSLayoutConstraint) -> NSLayoutConstraint {
        constraint.priority = .defaultHigh
        return constraint
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradientLayer.frame = bounds
        layoutLiveOverlayHost()
        applyBadgeCounterScale()
        layoutLibraryVideoPreviewIfNeeded()
        layoutCameraPreviewIfNeeded()
        layoutWebPreviewIfNeeded()
        layoutPDFPreviewIfNeeded()
        layoutCountdownClockIfNeeded()
        // Keep the float-mode shadow path matched to the current bounds.
        if layer.shadowOpacity > 0, bounds.width > 1, bounds.height > 1 {
            layer.shadowPath = UIBezierPath(
                roundedRect: bounds,
                cornerRadius: layer.cornerRadius
            ).cgPath
        }
    }

    // MARK: - Configuration

    /// Shows the live item, or a placeholder when `item` is nil (nothing live).
    ///
    /// - Parameter showsLocalTransport: When true (phone-only or AirPlay library video),
    ///   show play/pause chrome even without an Eclipse TV Multipeer link.
    /// - Parameter allowsStillFullscreenTap: When true (phone-only still), tap opens
    ///   fullscreen Preview.
    /// - Parameter usesRemoteVideoMonitor: When true (AirPlay / EclipseTV owns video),
    ///   show a black program monitor (no poster, no film glyph).
    /// - Parameter showsLiveBadge: When true (HDMI / AirPlay / EclipseTV), show
    ///   the LIVE overlay. Practice Mode keeps the preview without the badge.
    ///   `nil` uses the current HDMI / AirPlay / EclipseTV connection.
    func configure(
        with item: LibraryItemDTO?,
        thumbnail: UIImage?,
        isOnline: Bool,
        showsLocalTransport: Bool = false,
        allowsStillFullscreenTap: Bool = false,
        usesRemoteVideoMonitor: Bool = false,
        showsLiveBadge: Bool? = nil
    ) {
        let showLiveBadge = showsLiveBadge ?? LiveOutputRouting.showsHeroLiveBadge()
        guard let item = item else {
            allowsFullscreenTap = false
            let message = isOnline
                ? "Select item to go live"
                : "Connect to HDMI or AirPlay"
            applyContent(key: "placeholder:\(message)") {
                self.showPlaceholder(message: message)
            }
            return
        }

        let thumbToken = thumbnail.map { "\(ObjectIdentifier($0))" } ?? "nil"
        let fitToken: String
        if item.isVideo {
            fitToken = MediaFitSettings.isFill(forId: item.id) ? "video-fill" : "video-fit"
        } else if MediaFramingStore.hasFraming(forId: item.id) {
            fitToken = "custom"
        } else {
            fitToken = SlideshowPlaybackController.shared.contentModeForLiveStill(id: item.id)
                == .scaleAspectFill ? "fill" : "fit"
        }
        let key = "media:\(item.id):\(thumbToken):\(isOnline)"
            + ":local\(showsLocalTransport):fs\(allowsStillFullscreenTap):\(fitToken)"
            + ":monitor\(usesRemoteVideoMonitor):badge\(showLiveBadge)"
        pendingScrubPreviewURL = item.isVideo
            ? LocalMediaStore.shared.localURL(forId: item.id) : nil
        applyContent(key: key) {
            // After the snapshot. Tearing a live preview down first made the
            // dissolve start from the poster or an empty hero.
            self.clearWebPreview(parking: true)
            self.clearPDFPreview()
            self.clearScreensaverPreview()
            self.clearCameraPreview()
            if !showsLocalTransport {
                self.clearLibraryVideoPreview()
            }
            self.hideCountdownClock()
            self.hidePrompterLines()
            let showControls = item.isVideo && (isOnline || showsLocalTransport)
            if usesRemoteVideoMonitor {
                // Match the black stage behind the card — a grey fill + film glyph
                // reads as a two-tone empty monitor while the TV actually plays.
                self.backgroundColor = .black
                self.imageView.image = nil
                self.imageView.isHidden = true
                self.imageView.alpha = 1
                self.placeholderIcon.isHidden = true
            } else {
                // Video sits on black so the card matches the stage; stills keep the
                // light fill. Never put a film glyph on a video preview.
                self.backgroundColor = item.isVideo ? .black : .secondarySystemBackground
                if item.isVideo {
                    // No custom framing for video, so the poster follows Fit / Fill
                    // straight from the item's Screen Fit.
                    self.imageView.contentMode =
                        MediaFitSettings.mode(forId: item.id).contentMode
                    self.imageView.image = thumbnail
                } else {
                    let fallback = SlideshowPlaybackController.shared
                        .contentModeForLiveStill(id: item.id)
                    let framed = MediaFramingStore.framedStill(
                        thumbnail, forId: item.id, fallback: fallback
                    )
                    self.imageView.contentMode = framed.contentMode
                    self.imageView.image = framed.image
                    self.directAdjustStill = thumbnail.map { (item.id, $0) }
                }
                self.imageView.isHidden = false
                self.imageView.alpha = 1
                self.placeholderIcon.isHidden = thumbnail != nil || item.isVideo
                self.placeholderIcon.alpha = 1
                self.placeholderIcon.image = UIImage(systemName: "photo")
                self.placeholderIcon.tintColor = .tertiaryLabel
            }

            // LIVE badge; video transport uses the bottom gradient. Never show
            // image titles on the preview — art alone is enough.
            self.wantsPlaybackControls = showControls
            self.resetTapAffordances()
            self.allowsFullscreenTap = allowsStillFullscreenTap
            self.gradientLayer.isHidden = !showControls
            self.liveBadge.isHidden = !showLiveBadge
            self.titleLabel.isHidden = true
            self.subtitleLabel.isHidden = true
            self.controls.isHidden = !showControls
            self.applyCollapseChrome()
            // Without the badge this hero is Practice Mode, not program output.
            // Announcing "Live" there told VoiceOver users an audience was
            // watching a rehearsal.
            let state = showLiveBadge ? "Live" : "Practice"
            self.accessibilityLabel = self.isCompactPresentation
                ? "\(state), \(item.name), tap to expand"
                : allowsStillFullscreenTap
                    ? "\(state), \(item.name), tap for full screen"
                    : "\(state), \(item.name)"
            if showsLocalTransport && !usesRemoteVideoMonitor {
                self.setStaticPreviewHidden(true)
            }
        }
    }

    /// Text and icon colour that reads on an overlay fill: black on light
    /// fills (Blackout's White), white otherwise.
    static func overlayInk(on fill: UIColor) -> UIColor {
        var white: CGFloat = 0
        guard fill.getWhite(&white, alpha: nil) else { return .white }
        return white > 0.6 ? .black : .white
    }

    /// Live overlay (website / camera / black) — never shows leftover media art.
    /// - Parameter showsLiveBadge: When true (HDMI / AirPlay / EclipseTV), show
    ///   the LIVE overlay. Practice Mode keeps the preview without the badge.
    ///   `nil` uses the current HDMI / AirPlay / EclipseTV connection.
    /// - Parameter stableContentKey: When set, ticks (countdown remaining) do not
    ///   retrigger a hero crossfade.
    func configureOverlay(
        title: String,
        systemImage: String?,
        fillColor: UIColor,
        thumbnail: UIImage? = nil,
        thumbnailContentMode: UIView.ContentMode = .scaleAspectFill,
        keepVideoPreview: Bool = false,
        keepWebPreview: Bool = false,
        keepScreensaverPreview: Bool = false,
        keepCameraPreview: Bool = false,
        keepPDFPreview: Bool = false,
        showsLiveBadge: Bool? = nil,
        showsTransport: Bool = false,
        stableContentKey: String? = nil
    ) {
        let showLiveBadge = showsLiveBadge ?? LiveOutputRouting.showsHeroLiveBadge()
        let thumbToken = thumbnail.map { "\(ObjectIdentifier($0))" } ?? "nil"
        let key = stableContentKey ?? (
            "overlay:\(title):\(systemImage ?? ""):\(thumbToken)"
            + ":web\(keepWebPreview):ss\(keepScreensaverPreview):cam\(keepCameraPreview)"
            + ":pdf\(keepPDFPreview)"
            + ":badge\(showLiveBadge):transport\(showsTransport)"
            + ":fit\(thumbnailContentMode.rawValue):video\(keepVideoPreview)"
        )
        applyContent(key: key) {
            // After the snapshot, and only for previews this overlay is not keeping.
            if !keepWebPreview {
                self.clearWebPreview(parking: true)
            }
            if !keepScreensaverPreview {
                self.clearScreensaverPreview()
            }
            if !keepCameraPreview {
                self.clearCameraPreview()
            }
            if !keepPDFPreview {
                self.clearPDFPreview()
            }
            if !keepVideoPreview {
                self.clearLibraryVideoPreview()
            }
            self.hideCountdownClock()
            self.hidePrompterLines()
            self.backgroundColor = fillColor
            // Background / website / camera art fills the hero; a video link's
            // poster follows its Fit / Fill.
            self.imageView.contentMode = thumbnailContentMode
            self.imageView.image = thumbnail
            self.imageView.isHidden = thumbnail == nil
            if let systemImage {
                self.placeholderIcon.image = UIImage(systemName: systemImage)
                self.placeholderIcon.tintColor = Self.overlayInk(on: fillColor).withAlphaComponent(0.55)
                self.placeholderIcon.isHidden = thumbnail != nil
            } else {
                self.placeholderIcon.isHidden = true
            }

            self.wantsPlaybackControls = showsTransport
            self.resetTapAffordances()
            self.gradientLayer.isHidden = true
            self.liveBadge.isHidden = !showLiveBadge
            self.subtitleLabel.isHidden = true
            self.controls.isHidden = !showsTransport

            let hidingStatic = keepWebPreview || keepScreensaverPreview
                || keepCameraPreview
            self.titleLabel.isHidden = thumbnail != nil || hidingStatic || showsTransport
            self.titleLabel.textColor = Self.overlayInk(on: fillColor).withAlphaComponent(0.85)
            self.titleLabel.font = .systemFont(ofSize: 16, weight: .semibold)
            self.titleLabel.textAlignment = .center
            self.titleLabel.text = title
            self.applyCollapseChrome()
            self.accessibilityLabel = self.isCompactPresentation
                ? "\(title), tap to expand"
                : title
            if hidingStatic {
                self.setStaticPreviewHidden(true)
            }
        }
    }

    /// Creates the web-preview host once, pinned under LIVE chrome.
    func ensureWebPreviewHost() {
        if webPreviewHost != nil { return }
        let host = UIView()
        host.backgroundColor = .black
        host.clipsToBounds = true
        host.isUserInteractionEnabled = false
        host.translatesAutoresizingMaskIntoConstraints = false
        host.isHidden = true
        insertSubview(host, at: 0)
        NSLayoutConstraint.activate([
            host.topAnchor.constraint(equalTo: topAnchor),
            host.bottomAnchor.constraint(equalTo: bottomAnchor),
            host.leadingAnchor.constraint(equalTo: leadingAnchor),
            host.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        webPreviewHost = host
    }

    /// Hides the static thumb/placeholder while a live WKWebView fills the hero.
    func setStaticPreviewHidden(_ hidden: Bool) {
        imageView.alpha = hidden ? 0 : 1
        placeholderIcon.alpha = hidden ? 0 : 1
    }

    /// Keeps LIVE badge / labels above the embedded website preview.
    func bringWebPreviewChromeToFront() {
        if let host = webPreviewHost {
            insertSubview(host, at: 0)
        }
        bringSubviewToFront(liveBadge)
        bringSubviewToFront(titleLabel)
        bringSubviewToFront(subtitleLabel)
        bringSubviewToFront(controls)
        // Title and badge were just lifted. Put the dissolve back over the
        // picture so a preview installed mid-fade does not hard-cut.
        raiseInFlightTransitionSnapshot()
    }

    /// Empty Show hero while live output still belongs to another Show.
    func configureSelectToGoLive() {
        applyContent(key: "selectToGoLive") {
            self.allowsFullscreenTap = false
            // Placeholder clears the outgoing preview after the snapshot.
            self.showPlaceholder(message: "Select item to go live")
        }
    }

    /// Neutral empty hero (`tv` icon + centered message). No LIVE badge.
    private func showPlaceholder(message: String) {
        clearWebPreview(parking: true)
        clearPDFPreview()
        clearScreensaverPreview()
        clearCameraPreview()
        clearLibraryVideoPreview()
        hideCountdownClock()
        hidePrompterLines()
        resetTapAffordances()
        backgroundColor = .secondarySystemBackground
        imageView.image = nil
        imageView.isHidden = true
        imageView.alpha = 1
        placeholderIcon.isHidden = false
        placeholderIcon.alpha = 1
        placeholderIcon.image = UIImage(systemName: "tv")
        placeholderIcon.tintColor = .tertiaryLabel

        wantsPlaybackControls = false
        gradientLayer.isHidden = true
        liveBadge.isHidden = true
        subtitleLabel.isHidden = true
        controls.isHidden = true

        titleLabel.isHidden = false
        titleLabel.textColor = .secondaryLabel
        titleLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 2
        titleLabel.text = message
        applyCollapseChrome()
        accessibilityLabel = isCompactPresentation
            ? "\(message), tap to expand"
            : message
    }

    /// Compact mini: tap to return. Expanded: transport, slideshow browse, or
    /// whatever `heroExpandTarget` opens. The slide-ribbon, Screen Fit, Flip
    /// Camera, and expand buttons must stay tappable when shown.
    func applyInteractionForPresentation() {
        isUserInteractionEnabled =
            isCompactPresentation
            || wantsPlaybackControls
            || allowsSlideshowBrowse
            || allowsLibraryBrowse
            || heroExpandTarget != nil
            || slideshowRibbonButton != nil
            || screenFitButton != nil
            || cameraFlipButton != nil
            || cameraCaptureStack != nil
            || phonePreviewReturnButton != nil
            || directAdjustTarget != nil
            || allowsOverlayAdjust
            || allowsWebPreviewInteraction
    }

    /// Opens whatever fullscreen surface the expanded hero stands in for.
    ///
    /// Shares `heroExpandTarget` with the top-trailing expand control, so the
    /// visible affordance and the body tap can never disagree.
    @objc func handleFullscreenContentTap() {
        guard !isCompactPresentation else { return }
        requestExpandedPresentation()
    }

    /// Applies the latest playback state to the transport controls.
    func updatePlayback(_ state: PlaybackState) {
        controls.update(isPlaying: state.isPlaying, currentTime: state.currentTime, duration: state.duration)
        detachedTransport?.update(
            isPlaying: state.isPlaying, currentTime: state.currentTime, duration: state.duration
        )
    }

    /// FREEZE FRAME badge while Freeze holds the audience screen still.
    func setOutputFrozen(_ frozen: Bool) {
        guard isOutputFrozen != frozen else { return }
        isOutputFrozen = frozen
        UIView.animate(withDuration: 0.22, delay: 0, options: .curveEaseInOut) {
            self.applyOutputLockChrome()
        }
        syncHoldBadgeAfterToggle()
    }

    /// Amber hero stroke + LOCKED SCREEN badge (the Mac's words) while live output is locked.
    func setOutputLocked(_ locked: Bool) {
        guard isOutputLocked != locked else { return }
        isOutputLocked = locked
        UIView.animate(withDuration: 0.22, delay: 0, options: .curveEaseInOut) {
            self.applyOutputLockChrome()
        }
        syncHoldBadgeAfterToggle()
    }

    func applyOutputLockChrome() {
        liveBadge.textColor = .white
        if isPhonePreview {
            // Not program output, so neither the live blue nor the lock amber.
            layer.borderColor = UIColor.separator.cgColor
            liveBadge.backgroundColor = UIColor(white: 0.22, alpha: 0.92)
            liveBadge.text = "PREVIEW"
        } else if isBlackoutHold {
            layer.borderColor = UIColor.separator.cgColor
            liveBadge.backgroundColor = blackoutKind.fillColor
            liveBadge.textColor = blackoutKind == .white ? .black : .white
            liveBadge.text = blackoutKind.badgeText
        } else if isOutputFrozen {
            layer.borderColor = UIColor.liveStroke.cgColor
            liveBadge.backgroundColor = .liveStroke
            liveBadge.text = "FREEZE FRAME"
        } else if isOutputLocked {
            layer.borderColor = UIColor.systemOrange.cgColor
            liveBadge.backgroundColor = .systemOrange
            liveBadge.text = "LOCKED SCREEN"
        } else {
            layer.borderColor = UIColor.separator.cgColor
            liveBadge.backgroundColor = .liveStroke
            liveBadge.text = "LIVE"
        }
        // Width is owned by collapse chrome (counter-scales with the hero transform).
        applyCollapseChrome()
    }

    /// Dims the held picture and swaps the badge to BLACK SCREEN while Blackout holds.
    ///
    /// Re-applied after every hero refresh: content updates rewrite the badge's
    /// visibility (Practice hides it), and Blackout must always say so.
    /// - Parameters:
    ///   - holding: Blackout is on
    ///   - upNext: Title of the cue that follows Blackout, if any
    ///   - kind: Black or White, which names the badge
    func setBlackoutHold(_ holding: Bool, upNext: String?, kind: OutputBlankKind = .black) {
        if isBlackoutHold != holding || blackoutKind != kind {
            isBlackoutHold = holding
            blackoutKind = kind
            applyOutputLockChrome()
        }
        if holding {
            liveBadge.isHidden = false
            installBlackoutDimIfNeeded()
        } else {
            blackoutDimView?.removeFromSuperview()
            blackoutDimView = nil
        }
        applyBlackoutUpNext(holding ? upNext : nil)
        liveBadge.layer.borderWidth = holding ? 1 : 0
        liveBadge.layer.borderColor = UIColor.white.withAlphaComponent(0.6).cgColor
        guard holding else { return }
        if let dim = blackoutDimView { bringSubviewToFront(dim) }
        bringSubviewToFront(liveBadge)
        if let label = blackoutUpNextLabel { bringSubviewToFront(label) }
        bringSubviewToFront(controls)
        bringExpandControlToFront()
        let base = accessibilityLabel ?? ""
        if !base.hasPrefix("Blackout") {
            accessibilityLabel = upNext.map { "Blackout on, up next \($0). \(base)" }
                ?? "Blackout on. \(base)"
        }
    }

    /// Blackout, Freeze and Lock always say so on the hero, connected or not: with
    /// nothing connected (Practice Mode) the plain LIVE badge stays hidden, but
    /// BLACK SCREEN, FREEZE FRAME and LOCKED SCREEN still show. Re-applied after
    /// every hero refresh, since content passes rewrite the badge's visibility.
    func applyHoldBadgeVisibility() {
        guard isBlackoutHold || isOutputFrozen || isOutputLocked || isPhonePreview else { return }
        liveBadge.isHidden = false
        bringSubviewToFront(liveBadge)
        if let label = blackoutUpNextLabel { bringSubviewToFront(label) }
        bringSubviewToFront(controls)
        bringExpandControlToFront()
    }

    /// Freeze or Lock just changed: show its badge at once, or, when the last
    /// hold ends with nothing connected, hide the badge again as a plain LIVE
    /// badge would be (the next hero refresh settles it either way).
    private func syncHoldBadgeAfterToggle() {
        if isBlackoutHold || isOutputFrozen || isOutputLocked || isPhonePreview {
            applyHoldBadgeVisibility()
        } else {
            liveBadge.isHidden = !LiveOutputRouting.showsHeroLiveBadge()
        }
    }

    private func installBlackoutDimIfNeeded() {
        guard blackoutDimView == nil else { return }
        let dim = UIView()
        dim.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        dim.isUserInteractionEnabled = false
        dim.translatesAutoresizingMaskIntoConstraints = false
        addSubview(dim)
        NSLayoutConstraint.activate([
            dim.topAnchor.constraint(equalTo: topAnchor),
            dim.bottomAnchor.constraint(equalTo: bottomAnchor),
            dim.leadingAnchor.constraint(equalTo: leadingAnchor),
            dim.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
        blackoutDimView = dim
    }

    private func applyBlackoutUpNext(_ title: String?) {
        guard let title else {
            blackoutUpNextLabel?.removeFromSuperview()
            blackoutUpNextLabel = nil
            return
        }
        let label: PaddedLabel
        if let existing = blackoutUpNextLabel {
            label = existing
        } else {
            label = PaddedLabel()
            label.font = UIFontMetrics(forTextStyle: .caption1)
                .scaledFont(for: .systemFont(ofSize: 13, weight: .semibold))
            label.adjustsFontForContentSizeCategory = true
            label.textColor = .white
            label.backgroundColor = UIColor.black.withAlphaComponent(0.6)
            label.layer.cornerRadius = 6
            label.layer.masksToBounds = true
            label.lineBreakMode = .byTruncatingTail
            label.translatesAutoresizingMaskIntoConstraints = false
            addSubview(label)
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: liveBadge.trailingAnchor, constant: 8),
                label.centerYAnchor.constraint(equalTo: liveBadge.centerYAnchor),
                label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -56),
            ])
            blackoutUpNextLabel = label
        }
        label.text = "Up Next: \(title)"
        label.alpha = max(0, 1 - collapseProgress * 2)
    }

    // MARK: - Crossfade

    /// Instant update (Cut / same content) or snapshot dissolve matching AirPlay.
    func applyContent(key: String, update: () -> Void) {
        // A snapshot added as our own subview would inherit the collapse transform on
        // top of the scale it was captured at, so cut instead of dissolving while
        // the hero is anything but fully expanded.
        let shouldCrossfade = ExternalOutputSettings.contentTransition == .crossfade
            && presentedContentKey != nil
            && presentedContentKey != key
            && window != nil
            && bounds.width > 0
            && collapseProgress <= 0.01

        presentedContentKey = key
        scrubPreviewURL = pendingScrubPreviewURL
        pendingScrubPreviewURL = nil
        guard shouldCrossfade else {
            update()
            // A repeat pass for the same content skips a new dissolve. Countdown
            // re-raises its clock on every pass, which would paint the digits on
            // top of the dissolve already running — a hard cut of the numbers.
            raiseInFlightTransitionSnapshot()
            return
        }

        transitionSnapshot?.removeFromSuperview()
        // `snapshotView` can come back nil (seen on iOS 26 before the hero's first
        // commit), which silently turned the dissolve into a hard cut; fall back to
        // rendering the layer into a still.
        let snapshot = snapshotView(afterScreenUpdates: false) ?? renderedSnapshot()
        update()

        guard let snapshot else { return }
        snapshot.frame = bounds
        snapshot.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(snapshot)
        // Keep chrome above the dissolve (LIVE badge / transport).
        bringSubviewToFront(liveBadge)
        bringSubviewToFront(controls)
        transitionSnapshot = snapshot

        // No hold before the fade: the new content is already laid out under the
        // snapshot, and the 0.08 s pause read as lag after a tap.
        UIView.animate(
            withDuration: ContentTransitionStyle.crossfadeDuration,
            delay: 0,
            options: [.curveEaseInOut, .allowUserInteraction]
        ) {
            snapshot.alpha = 0
        } completion: { [weak self] _ in
            snapshot.removeFromSuperview()
            if self?.transitionSnapshot === snapshot {
                self?.transitionSnapshot = nil
            }
        }
    }

    /// Makes the next `applyContent` repaint even if its key matches.
    ///
    /// A pinch draws the still straight into `imageView`, so the content the key
    /// names is no longer what is on screen.
    func forgetPresentedContent() {
        presentedContentKey = nil
    }

    /// The hero as it looks now, drawn into a still (fallback for `snapshotView`).
    private func renderedSnapshot() -> UIView? {
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat.preferred()
        format.opaque = false
        let image = UIGraphicsImageRenderer(bounds: bounds, format: format).image { context in
            layer.render(in: context.cgContext)
        }
        let still = UIImageView(image: image)
        still.contentMode = .scaleToFill
        return still
    }

    /// Keeps an in-flight dissolve above content a same-key update just brought forward.
    func raiseInFlightTransitionSnapshot() {
        guard let snapshot = transitionSnapshot, snapshot.superview === self else { return }
        bringSubviewToFront(snapshot)
        bringSubviewToFront(liveBadge)
        bringSubviewToFront(controls)
    }
}
