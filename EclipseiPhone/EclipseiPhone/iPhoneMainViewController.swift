//
//  iPhoneMainViewController.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit
import MultipeerConnectivity
import PhotosUI
import AVFoundation
import UniformTypeIdentifiers
import os

/// The home pager. It moves only by a swipe or a tab.
///
/// UIKit scrolls every enclosing scroll view to reveal a text field that takes
/// focus (Library search, a playlist name). In a pager that reads as a sideways
/// nudge: the page ends up off-centre, and far enough towards Home it would count as
/// a swipe that closes the open Show.
///
/// A swipe that starts on a strip that scrolls sideways by itself (a Show's ribbon
/// of cards, a Home row, a zoomed website or PDF in the hero) belongs to that
/// strip alone. UIKit otherwise hands the pager whatever the strip cannot use
/// once it reaches its end, and the whole page nudges sideways under the finger.
final class HomePagerScrollView: UIScrollView {
    override func scrollRectToVisible(_ rect: CGRect, animated: Bool) {}

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === panGestureRecognizer,
           isOnSidewaysScroller(gestureRecognizer.location(in: self)) {
            return false
        }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }

    /// True when the view under `point` sits inside a scroll view of its own
    /// (anywhere between it and the pager) that moves sideways.
    func isOnSidewaysScroller(_ point: CGPoint) -> Bool {
        var view = hitTest(point, with: nil)
        while let current = view, current !== self {
            if let scroller = current as? UIScrollView,
               HomePagerSwipeRule.ownsSidewaysSwipes(
                   isScrollEnabled: scroller.isScrollEnabled,
                   contentWidth: scroller.contentSize.width
                       + scroller.adjustedContentInset.left
                       + scroller.adjustedContentInset.right,
                   visibleWidth: scroller.bounds.width,
                   alwaysBouncesSideways: scroller.alwaysBounceHorizontal
               ) {
                return true
            }
            view = current.superview
        }
        return false
    }
}

/// Which inner scroll views keep sideways swipes away from the home pager.
enum HomePagerSwipeRule {
    /// A scroll view owns sideways swipes when it can move sideways: more content
    /// than fits, or a strip that always bounces (a ribbon with only a few cards).
    /// A plain up-and-down list or grid does not, so the pager still turns there.
    static func ownsSidewaysSwipes(
        isScrollEnabled: Bool,
        contentWidth: CGFloat,
        visibleWidth: CGFloat,
        alwaysBouncesSideways: Bool
    ) -> Bool {
        guard isScrollEnabled, visibleWidth > 0 else { return false }
        return alwaysBouncesSideways || contentWidth > visibleWidth + 1
    }
}

class iPhoneMainViewController: UIViewController {
    
    // MARK: - UI Elements

    /// Top header: connection status (leading) and the blue "+" media button (trailing).
    let headerBar = HomeHeaderBar()

    /// The library grid is the home screen; it's embedded as a child view controller.
    lazy var libraryViewController = LibraryGridViewController(connectionManager: connectionManager)

    /// Music list; pager page on compact, drawer or pinned sidebar on regular width.
    lazy var audioLibraryViewController = AudioLibraryViewController(embedded: true)

    /// Horizontal pager. Compact width: Home, Library, Show, Music (`HomeTab`), with
    /// the Home / Show grid standing in whichever of its two slots matches its mode.
    /// Regular width: the grid alone (Music is the drawer, Library a pushed page).
    let homePagerScrollView: UIScrollView = {
        let scroll = HomePagerScrollView()
        scroll.isPagingEnabled = true
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.bounces = false
        scroll.alwaysBounceVertical = false
        scroll.isDirectionalLockEnabled = true
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.translatesAutoresizingMaskIntoConstraints = false
        return scroll
    }()

    /// Navigation stack for the Music page. An open playlist stays here so
    /// Show ↔ Music paging returns to that playlist instead of the library list.
    var audioLibraryNavController: HomeTabPageNavigationController?
    /// Page the compact pager is settled on (or heading for).
    var homeTab: HomeTab = .home
    /// True while the home screen is the four-page pager with text tabs.
    var isHomeTabPaging = false
    /// True while a tab tap is sliding the pager to its page.
    var isAnimatingHomePager = false
    /// True while the pager itself is switching the grid between Home and Show,
    /// so the change is not mistaken for one the pager should follow.
    var isMovingGridForPaging = false
    /// Grid mode as of the last change, to tell opening a Show from closing one.
    var wasGridInShowMode = false
    /// Page the header's search is filtering after a result was tapped; `nil`
    /// while the whole-app results list shows (or no search is open).
    var searchingTab: HomeTab?
    /// Whole-app search results: the search page, one swipe left of Home.
    let appSearchResultsView = AppSearchResultsView()
    /// Whole-app search results on a full iPad canvas: a layer under the header.
    let canvasSearchResultsView = AppSearchResultsView()
    /// Views VoiceOver skips while those results cover them (restored after).
    var canvasSearchCoveredViews: [UIView] = []
    /// True while the pager rests on (or is heading for) the search page.
    /// `homeTab` keeps the page search was opened from, which Cancel returns to.
    /// The header follows it, so the search page never shows the "+" (or Lock /
    /// Freeze / Blackout) of the page search was opened from.
    var isSearchPageInFront = false {
        didSet { headerBar.setSearchPageInFront(isSearchPageInFront) }
    }
    var searchPageWidthConstraint: NSLayoutConstraint?
    var searchPageTopConstraint: NSLayoutConstraint?
    /// Show that was open when the grid last changed (a search belongs to it).
    var searchedShowId: UUID?
    /// The Show the Show tab returns to after a visit to Home.
    var lastOpenShowId: UUID?
    /// Library as a pager page: browse and preview, never add-to-Show.
    var libraryPageNavController: HomeTabPageNavigationController?
    var libraryPagePicker: MediaLibraryPickerViewController?
    /// Shown in the Show slot when there is no Show to open.
    let showPlaceholderView = HomeShowPlaceholderView()
    /// Where the grid stands in the pager (Home slot or Show slot).
    var gridPageLeadingConstraint: NSLayoutConstraint?
    var libraryPageLeadingConstraint: NSLayoutConstraint?
    var libraryTabPageWidthConstraint: NSLayoutConstraint?
    var libraryPageTopConstraint: NSLayoutConstraint?
    var showPlaceholderLeadingConstraint: NSLayoutConstraint?
    var showPlaceholderWidthConstraint: NSLayoutConstraint?
    var showPlaceholderTopConstraint: NSLayoutConstraint?
    var musicPageLeadingConstraint: NSLayoutConstraint?
    var musicPageTopConstraint: NSLayoutConstraint?
    /// Header height: the row, plus the text tabs when they sit under it.
    var headerHeightConstraint: NSLayoutConstraint?
    /// True when Library and Music share the home screen (unused; drawer-only on
    /// regular width). Kept so layout math can still branch on `.split`.
    var isHomeSplitLayout = false
    /// Legacy pinned-sidebar preference (ignored for layout; regular is drawer).
    var isMusicSidebarPinned = HomeMusicLayout.isPinned()
    /// True while Music is hosted in the floating drawer (regular width).
    var isMusicInDrawer = false
    /// Overlay drawer for Music on regular width.
    let musicDrawer = HomeMusicDrawerView()
    /// Pager constraints for the Music page; empty while Music is in the drawer.
    var musicPagerConstraints: [NSLayoutConstraint] = []
    /// Pins Library to the pager’s trailing edge when Music is not a pager page.
    var libraryTrailingToContentConstraint: NSLayoutConstraint?
    /// Right-edge pan that opens the Music drawer.
    var musicEdgePanRecognizer: UIScreenEdgePanGestureRecognizer?
    /// Width of the Library page (full pager width, or remaining space in split).
    var libraryPageWidthConstraint: NSLayoutConstraint?
    /// Width of the Music page (full pager width, or sidebar in split).
    var musicPageWidthConstraint: NSLayoutConstraint?
    /// Pager pinned under the library header (Library page / split).
    var homePagerTopToHeaderConstraint: NSLayoutConstraint?
    /// Pager pinned to the safe area (compact Music page — Music has its own nav bar).
    var homePagerTopToSafeAreaConstraint: NSLayoutConstraint?

    /// Determinate progress and a working Cancel while picked media downloads
    /// from iCloud. Separate from the transfer toast and `cancelButton`, which belong
    /// to the Multipeer transfer that happens after an import.
    let importProgressView = MediaImportProgressView()

    /// Cancels an in-flight EclipseTV transfer; status itself is a presentation toast.
    let cancelButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitle("Cancel", for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 18, weight: .medium)
        button.backgroundColor = .systemRed
        button.setTitleColor(.white, for: .normal)
        button.layer.cornerRadius = CornerRadii.standard
        button.alpha = 0
        button.isHidden = true
        return button
    }()

    // MARK: - Properties
    
    let connectionManager = iPhoneConnectionManager()
    var selectedPeer: MCPeerID?
    /// When true (the default), Multipeer browsing/auto-connect to the Eclipse TV app
    /// is off until the user explicitly connects. AirPlay (Camera/Web) is unaffected.
    var isConnectionPaused = true
    var autoConnectTimer: Timer?
    /// Retained for cleanup; connection troubleshooting alerts are no longer scheduled.
    var connectionHintTimer: Timer?
    var isShowingPicker = false // Track if we're showing the image picker
    /// Tracks the iCloud downloads behind an in-flight Photos import.
    let photoImportSession = PhotoImportSession()
    let logger = Logger(subsystem: "com.eclipseapp.ios", category: "MainViewController")
    var currentTempFileURL: URL? // Track temp files for cleanup
    /// When set, the active `AspectCropViewController` is cropping a video (not a still).
    var pendingVideoCropURL: URL?
    /// Poster held across a video edit crop; reused after export.
    var pendingVideoThumbnail: UIImage?
    /// Size of the still shown in the video cropper (for mapping crop → video pixels).
    var pendingVideoCropPreviewSize: CGSize?
    /// When set, the cropper is re-editing an existing library item (not a new add).
    var pendingEditItemId: String?
    /// When set, the thumbnail picker updates an existing video’s poster (not a new add).
    var pendingThumbnailEditItemId: String?
    /// When set, the next successfully added media item is also appended to this album.
    var pendingAlbumId: UUID?
    /// A PDF picked from the Library page's "+" joins the Library only, never the
    /// Show that happens to be open behind it.
    var pendingPDFLibraryOnly = false
    /// When set with `pendingSlideshowName`, the next image batch becomes a Slideshow.
    var pendingSlideshowShowId: UUID?
    /// Name for the Slideshow created from the next image-only import batch.
    var pendingSlideshowName: String?
    /// When true, the next image pick updates the Background tile instead of the library.
    var pendingLogoPick = false
    /// Photos pick for custom Screensaver (image or video).
    var pendingScreensaverPick = false
    /// Distinguishes PDF vs audio document-picker results.
    var pendingDocumentKind: PendingDocumentKind = .pdf

    enum PendingDocumentKind {
        case pdf
        case audio
    }

    /// Floating mini player card for ambient music.
    let audioMiniPlayer = AudioMiniPlayerView()
    /// Persistent Music control. Regular: toggles the drawer. Compact: picker,
    /// or shows and hides the card.
    let audioMiniBubble = AudioMiniPlayerBubbleView()
    /// Round Camera button, bottom-leading corner (mirrors the Music circle).
    let homeCameraButton = HomeCameraButton()
    /// When true, the bar is hidden; the Music circle stays visible.
    /// Ambient control prefers the floating bubble; expand is temporary.
    var audioMiniCollapsed = true
    /// Tracks session edge so the Music picker dismisses only when playback starts.
    var hadActiveAudioSession = false
    /// True while the bubble ↔ card morph is in flight.
    var isAudioMiniChromeAnimating = false
    var audioMiniHeightConstraint: NSLayoutConstraint?
    /// Width of the floating card (`compactWidth`, squeezed on narrow phones).
    var audioMiniCardWidthConstraint: NSLayoutConstraint?
    var audioPlayerObserver: NSObjectProtocol?
    
    // MARK: - Lifecycle
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupConnectionManager()
        setupNotificationObservers()
        // iOS 27+: external display scenes only connect after a scene accessory is
        // registered on a presented main-interface VC. No-op on iOS 18–26.
        ExternalDisplaySceneAccessory.register(on: self)
        registerForTraitChanges(
            [UITraitHorizontalSizeClass.self]
        ) { (self: Self, _: UITraitCollection) in
            self.updateHomeSplitLayoutIfNeeded()
            self.applyHomePagerTopAttachment()
            self.syncAudioMiniLayoutIfNeeded()
            self.refreshLibraryMenu()
        }
        registerForTraitChanges(
            [UITraitVerticalSizeClass.self]
        ) { (self: Self, _: UITraitCollection) in
            // Phone landscape locks paging on the Show page (grid|preview split)
            // and moves the text tabs up into the header row.
            self.applyHomePagerTopAttachment()
            self.setHomePagingEnabled(true)
            self.syncAudioMiniLayoutIfNeeded()
        }

        navigationController?.isNavigationBarHidden = true
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
        // The home screen uses its own custom header bar, so keep the nav bar hidden.
        navigationController?.setNavigationBarHidden(true, animated: animated)
        
        // Eclipse TV app link is opt-in; don't browse/auto-connect on appear.
        if !isShowingPicker {
            if isConnectionPaused {
                headerBar.setConnectionState(.paused)
            } else {
                startSearching()
            }
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        presentWelcomeIfNeeded()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateHomeSplitLayoutIfNeeded()
        syncHomePagerOffsetIfNeeded()
        // Library decides side-by-side after its own layout; dock the mini bar after.
        syncAudioMiniLayoutIfNeeded()
        refreshHomeCameraButton()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        
        // Only invalidate timers if we're not going to the image picker
        if !isShowingPicker {
            invalidateAllTimers()
        }
        
        // Clean up any remaining temp files if view is disappearing
        if let tempURL = currentTempFileURL {
            cleanupTempFile(at: tempURL)
            currentTempFileURL = nil
        }
        
        // Only stop searching if we're not going to the image picker
        // This way, we maintain our connection while picking images
        if !isShowingPicker {
            stopSearching()
        }
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
        invalidateAllTimers()
        
        // Clean up any remaining temp files
        if let tempURL = currentTempFileURL {
            cleanupTempFile(at: tempURL)
        }
    }
    
    // MARK: - Helper Methods
    
    func showVideoThumbnailPreview(for videoURL: URL, notice: String? = nil) {
        let previewController = VideoThumbnailPreviewViewController(
            videoURL: videoURL, notice: notice
        )
        previewController.delegate = self
        previewController.modalPresentationStyle = .overFullScreen
        presentationAnchor.present(previewController, animated: true)
    }

    func showImagePreview(for image: UIImage) {
        let previewController = ImagePreviewViewController(
            image: image,
            sendsToAppleTV: isConnected()
        )
        previewController.delegate = self
        previewController.modalPresentationStyle = .overFullScreen
        presentationAnchor.present(previewController, animated: true)
    }

    /// In Vertical mode, forces a 9:16 crop when the image isn't already that aspect;
    /// otherwise opens the normal confirm preview.
    func presentImageAddFlow(for image: UIImage) {
        let size = MediaAspect.orientedPixelSize(of: image)
        if MediaAspect.requiresVerticalCrop,
           !MediaAspect.matches(size, target: MediaAspect.vertical) {
            let cropper = AspectCropViewController(image: image, targetAspect: MediaAspect.vertical)
            cropper.delegate = self
            cropper.modalPresentationStyle = .overFullScreen
            presentationAnchor.present(cropper, animated: true)
            return
        }
        showImagePreview(for: image)
    }
    
    func isConnected() -> Bool {
        guard let peer = selectedPeer else {
            return false
        }
        
        // Ask connection manager if we're connected to this peer
        return connectionManager.isConnectedToPeer(peer)
    }
    
    // MARK: - Private Methods
    
    private func invalidateAllTimers() {
        autoConnectTimer?.invalidate()
        autoConnectTimer = nil
        connectionHintTimer?.invalidate()
        connectionHintTimer = nil
    }
    
    func cleanupTempFile(at url: URL) {
        DispatchQueue.global(qos: .utility).async { [logger] in
            do {
                try FileManager.default.removeItem(at: url)
                logger.debug("Cleaned up temp file: \(url.lastPathComponent, privacy: .public)")
            } catch {
                logger.error("Failed to cleanup temp file: \(error.localizedDescription)")
            }
        }
    }
    
}
