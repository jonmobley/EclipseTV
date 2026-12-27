//
//  ExternalDisplayManager.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import AVFoundation
import UIKit
import os.log

/// Coordinates content shown on an AirPlay / wired external display.
///
/// When iOS offers a `.windowExternalDisplayNonInteractive` scene, attaching a
/// window replaces system mirroring with app-owned fullscreen content. The phone
/// keeps its normal UI; the TV shows the selected item / camera / web / PDF.
///
/// No companion app, entitlement, or Apple TV-side change is required.
@MainActor
final class ExternalDisplayManager {

    /// Overlay content that takes priority over the library live item.
    enum OverlaySource: Equatable {
        case camera
        case web(URL)
        case webVideo(WebVideoLink)
        case pdf(URL)
        case countdown
        case prompter
    }

    /// Shared instance; started once from the main scene delegate.
    static let shared = ExternalDisplayManager()

    /// Posted when an external display connects or disconnects so UI (e.g. the header)
    /// can reflect that presentation is active.
    static let didChangeNotification = Notification.Name("ExternalDisplayManager.didChange")
    /// UserInfo key on `didChangeNotification` when an external display truly dropped.
    static let disconnectReasonKey = "disconnected"

    /// Posted when camera presentation ends because another source was presented or
    /// the display was cleared (so the phone camera UI can dismiss).
    static let cameraDidEndNotification = Notification.Name("ExternalDisplayManager.cameraDidEnd")
    /// Posted whenever `isCameraLive` flips: the camera goes live, parks on a
    /// still, resumes, or ends. Cheap; carries nothing.
    static let cameraLiveDidChangeNotification =
        Notification.Name("ExternalDisplayManager.cameraLiveDidChange")

    /// True when something on the phone still shows the camera after it leaves the
    /// output (the open Show's Camera card), so ending camera mode keeps capture
    /// running. The Show grid sets it; leaving the Show stops capture there.
    var keepsCameraSessionWarm: (() -> Bool)?

    /// Posted when web presentation ends so the phone preview can dismiss.
    static let webDidEndNotification = Notification.Name("ExternalDisplayManager.webDidEnd")

    /// Posted when PDF presentation ends so the phone reader can dismiss.
    static let pdfDidEndNotification = Notification.Name("ExternalDisplayManager.pdfDidEnd")
    /// Posted when the Prompter overlay is torn down (another item went live, display
    /// disconnected, or Stop Live). The controller keeps its position.
    static let prompterDidEndNotification = Notification.Name("ExternalDisplayManager.prompterDidEnd")

    /// Whether an external display scene is attached and showing app content.
    private(set) var isConnected = false {
        didSet { holdMicWhileCameraOnScreen() }
    }

    /// True when an external scene is connected, or (iOS 27+) when the scene
    /// accessory reports a display is available before the scene attaches.
    var isAirPlayAvailable: Bool {
        isConnected || ExternalDisplaySceneAccessory.isDisplayAvailable
    }

    /// Active overlay (camera, web, or PDF), if any.
    private(set) var overlaySource: OverlaySource? {
        didSet {
            announceCameraLiveIfChanged()
            holdMicWhileCameraOnScreen()
        }
    }

    /// Camera overlay is active, but output is temporarily showing a still
    /// (Show Background, or a user cutaway). Phone camera UI stays open; session keeps running.
    private(set) var parkedCameraStill: CameraParkedStill? {
        didSet { announceCameraLiveIfChanged() }
    }

    /// Last `isCameraOnScreen` value that was announced.
    private var announcedCameraOnScreen = false

    /// The camera is what the audience sees: live, and not under Blackout,
    /// which keeps it running (`beginBlackout`).
    var isCameraOnScreen: Bool {
        isCameraLive && !isBlackLive
    }

    private func holdMicWhileCameraOnScreen() {
        CameraManager.shared.setCameraOnExternalScreen(isConnected && isCameraModeActive)
    }

    /// Posts `cameraLiveDidChangeNotification` when `isCameraOnScreen` really flips.
    /// Going live with the camera posts no `didChangeNotification` (that one is
    /// expensive), so small "camera is live" indicators listen for this instead.
    private func announceCameraLiveIfChanged() {
        let onScreen = isCameraOnScreen
        guard onScreen != announcedCameraOnScreen else { return }
        announcedCameraOnScreen = onScreen
        NotificationCenter.default.post(name: Self.cameraLiveDidChangeNotification, object: self)
    }

    /// True while `parkedCameraStill` is set.
    var isCameraParkedOnStill: Bool { parkedCameraStill != nil }

    /// Parked on a quick-change still (not Show Background).
    var isParkedOnQuickChangeStill: Bool {
        if case .cutaway = parkedCameraStill { return true }
        return false
    }

    /// Camera Show tile is live for the feed or a parked quick-change still.
    var isCameraTileLive: Bool {
        CameraStillRibbon.cameraTileIsLive(
            isCameraLive: isCameraLive,
            parked: parkedCameraStill
        )
    }

    /// Quick-change art for the Camera tile while that still is on program.
    var cameraTileParkedStillImage: UIImage? {
        guard case .cutaway(let id) = parkedCameraStill else { return nil }
        return CameraAlternateStillStore.shared.image(for: id) ?? CameraKitStore.shared.image(for: id)
    }

    /// AirPlay source for the parked still, if any.
    var parkedStillPresentationSource: PresentationSource? {
        switch parkedCameraStill {
        case .background:
            return LogoStore.shared.presentationSource
        case .cutaway(let id):
            return CameraAlternateStillStore.shared.presentationSource(for: id)
                ?? CameraKitStore.shared.presentationSource(for: id)
        case nil:
            return nil
        }
    }

    /// True when program is the Show Background still.
    var isShowingBackgroundStill: Bool {
        guard case .image(let url, _, _) = lastSource?.content else { return false }
        return LogoStore.shared.isLogoFileURL(url)
    }

    /// Whether camera mode owns the overlay (session may still be running).
    var isCameraModeActive: Bool {
        if case .camera = overlaySource { return true }
        return false
    }

    /// Whether the live camera is the active AirPlay presentation source.
    var isCameraLive: Bool {
        isCameraModeActive && !isCameraParkedOnStill
    }

    /// Whether a web page is the active presentation source (AirPlay path).
    var isWebLive: Bool {
        if case .web = overlaySource { return true }
        return false
    }

    /// Whether the countdown clock is the active presentation source.
    var isCountdownLive: Bool {
        if case .countdown = overlaySource { return true }
        return false
    }

    /// Whether the Prompter script is the active presentation source.
    var isPrompterLive: Bool {
        if case .prompter = overlaySource { return true }
        return false
    }

    /// URL of the live web overlay, if any.
    var liveWebURL: URL? {
        guard case .web(let url) = overlaySource else { return nil }
        return url
    }

    /// Whether the QuestPoll projector page is on the external display.
    var isQuestPollLive: Bool {
        guard let liveWebURL else { return false }
        return QuestPollConfig.isPresentURL(liveWebURL)
    }

    /// Whether a PDF is the active presentation source (AirPlay path).
    var isPDFLive: Bool {
        if case .pdf = overlaySource { return true }
        return false
    }

    /// Bookmark that owns the live web overlay (survives closing the phone browser).
    private(set) var liveWebPageId: UUID?

    /// Bookmark that owns the live web-video overlay / direct-file playback.
    private(set) var liveWebVideoPageId: UUID?

    /// Bookmark that owns the live PDF overlay (survives closing the phone reader).
    private(set) var livePDFDocumentId: UUID?

    /// How the live PDF is viewed (page, zoom, scroll, presets). Written by
    /// whichever phone view drives it (`PDFReaderDriver`); the TV follows.
    private(set) var pdfViewState = PDFLiveViewState()

    /// Whether a joined (cloud) album item is sticky-live on the external display.
    /// Survives closing the Join browser; cleared when home-grid content takes over.
    private(set) var isJoinedLive = false

    /// Whether any overlay (camera, web, or PDF) is currently live.
    var isOverlayLive: Bool { overlaySource != nil }

    /// What AirPlay is showing (or would show), including Screensaver fallback.
    /// Nil when no external display is attached.
    var presentedSource: PresentationSource? {
        guard isConnected else { return nil }
        return resolvedPresentationSource()
    }

    /// Supplies the source to show when a screen connects with nothing presented yet
    /// (e.g. an item is already live when the user starts mirroring). Set by the grid.
    var currentSourceProvider: (() -> PresentationSource?)?

    /// Retained so the external window isn't deallocated (which falls back to mirroring).
    private(set) var externalWindow: UIWindow?
    private(set) var presentationVC: PresentationViewController?
    private var lastSource: PresentationSource? {
        didSet { announceCameraLiveIfChanged() }
    }
    /// What to put back when blackout is toggled off.
    private var blackoutRestore: BlackoutRestore?
    private var lifecycleObservers: [NSObjectProtocol] = []
    /// Coalesces transient `sceneDidDisconnect` during app-switcher / background.
    private var disconnectWorkItem: DispatchWorkItem?
    /// The TV scene went away while the app was not in front; decided on return.
    private var isDisconnectAwaitingReturn = false
    private var backgroundTaskID = UIBackgroundTaskIdentifier.invalid
    private let logger = Logger(subsystem: "com.eclipseapp.ios", category: "ExternalDisplay")

    private struct BlackoutRestore {
        let source: PresentationSource
        let joined: Bool
        let webPageId: UUID?
        let pdfDocumentId: UUID?
    }

    private init() {}

    // MARK: - Lifecycle

    /// Marks the manager ready and begins watching for external display scenes.
    func start() {
        guard lifecycleObservers.isEmpty else {
            refreshConnection()
            return
        }

        let center = NotificationCenter.default
        lifecycleObservers = [
            center.addObserver(
                forName: UIApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.disconnectWorkItem?.cancel()
                    self?.refreshConnection()
                    self?.keepPresentationAlive()
                    self?.recheckDisconnectAfterReturn()
                }
            },
            center.addObserver(
                forName: UIApplication.willResignActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                // App switcher / Control Center: keep the TV window unhidden so iOS
                // doesn't fall back to phone mirroring.
                Task { @MainActor in
                    self?.keepPresentationAlive()
                }
            },
            center.addObserver(
                forName: UIApplication.didEnterBackgroundNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.beginBackgroundPresentationTask()
                    self?.keepPresentationAlive()
                }
            },
            center.addObserver(
                forName: UIScene.didActivateNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.disconnectWorkItem?.cancel()
                    self?.refreshConnection()
                    self?.keepPresentationAlive()
                }
            },
            center.addObserver(
                forName: UIScene.willConnectNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.disconnectWorkItem?.cancel()
                    self?.refreshConnection()
                    self?.keepPresentationAlive()
                }
            },
            center.addObserver(
                forName: UIScreen.modeDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] note in
                let screen = note.object as? UIScreen
                Task { @MainActor in
                    self?.screenModeDidChange(screen)
                }
            }
        ]
        refreshConnection()
    }

    /// Re-asserts the external window so AirPlay stays on app content (not mirror).
    /// Safe to call from background / resign-active transitions.
    func keepPresentationAlive() {
        guard let window = externalWindow else {
            refreshConnection()
            return
        }
        // Hiding or releasing this window is what returns AirPlay to mirroring.
        if window.isHidden {
            window.isHidden = false
        }
        if let scene = window.windowScene,
           UIApplication.shared.connectedScenes.contains(scene),
           let root = window.rootViewController as? PresentationViewController {
            presentationVC = root
            isConnected = true
            if let source = resolvedPresentationSource() {
                lastSource = source
                root.showIfNeeded(source)
            }
        } else {
            refreshConnection()
        }
    }

    /// Attaches (or reuses) a presentation window on `windowScene`.
    /// - Returns: The external window, retained by the manager.
    @discardableResult
    func attach(to windowScene: UIWindowScene) -> UIWindow {
        // Before the window exists, so its first layout uses the screen's real shape.
        refreshScreenSignal(for: windowScene.screen)
        if let existing = externalWindow,
           existing.windowScene === windowScene,
           let root = existing.rootViewController as? PresentationViewController {
            existing.isHidden = false
            markConnected(presentationVC: root)
            return existing
        }

        if let existing = windowScene.windows.first,
           let root = existing.rootViewController as? PresentationViewController {
            existing.isHidden = false
            externalWindow = existing
            markConnected(presentationVC: root)
            return existing
        }

        let presentationVC = PresentationViewController()
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = presentationVC
        // Unhiding kicks AirPlay out of phone-mirroring into this window's content.
        window.isHidden = false
        externalWindow = window
        markConnected(presentationVC: presentationVC)
        logger.info("Attached presentation window to external display scene")
        return window
    }

    /// Called when an external scene reports disconnect.
    ///
    /// iOS often fires this during app-switcher / background even though AirPlay is
    /// still up. Dropping the window immediately forces phone mirroring — so we keep
    /// the window retained and only tear down if no external scene returns.
    func didDisconnect(from scene: UIScene? = nil) {
        if let scene = scene as? UIWindowScene,
           let externalWindow,
           externalWindow.windowScene !== scene {
            return
        }
        guard isConnected || presentationVC != nil || externalWindow != nil else { return }

        disconnectWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.finalizeDisconnectIfNeeded()
        }
        disconnectWorkItem = work
        // Keep presentation alive across the transition; finalize only if still gone.
        keepPresentationAlive()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: work)
    }

    private func finalizeDisconnectIfNeeded() {
        if hasExternalDisplayScene() {
            refreshConnection()
            keepPresentationAlive()
            return
        }
        // Leaving the app drops the TV scene too. Clearing now would forget the
        // live website or camera before the user is back.
        if UIApplication.shared.applicationState != .active {
            isDisconnectAwaitingReturn = true
            endBackgroundPresentationTask()
            return
        }
        logger.info("External display disconnected")

        // Capture resume time while the AirPlay player is still alive.
        parkCurrentVideoForDisconnect()

        // Drop TV-side players / web / camera layer. Do not stop the phone camera
        // session or dismiss phone browser/PDF — those stay useful offline.
        presentationVC?.showIdle()
        if overlaySource == .camera {
            dropCameraOverlayAfterDisconnect()
        } else if overlaySource != nil {
            if overlaySource == .prompter {
                PrompterController.shared.endLive()
            }
            if overlaySource == .countdown {
                CountdownController.shared.endLive()
            }
            overlaySource = nil
            parkedCameraStill = nil
            liveWebPageId = nil
            liveWebVideoPageId = nil
            livePDFDocumentId = nil
        }

        isJoinedLive = false
        blackoutRestore = nil
        // Do not set `window.windowScene = nil` — that forces mirroring.
        externalWindow = nil
        presentationVC = nil
        isConnected = false
        refreshScreenSignal(for: nil)
        PresentationAudioSession.reset()
        PresentationPrewarmer.shared.clear()
        endBackgroundPresentationTask()
        updateIdleTimer()
        NotificationCenter.default.post(
            name: Self.didChangeNotification,
            object: self,
            userInfo: [Self.disconnectReasonKey: true]
        )
    }

    /// Gives the TV scene a moment to reconnect before a held disconnect is applied.
    /// Its own timer: scene activation cancels `disconnectWorkItem`.
    private func recheckDisconnectAfterReturn() {
        guard isDisconnectAwaitingReturn else { return }
        isDisconnectAwaitingReturn = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            self?.finalizeDisconnectIfNeeded()
        }
    }

    /// Parks library-video resume before disconnect tears down the AirPlay player.
    private func parkCurrentVideoForDisconnect() {
        guard let lastSource else { return }
        parkLeavingVideoIfNeeded(replacing: lastSource, with: .black)
    }

    private func hasExternalDisplayScene() -> Bool {
        extraScreenWindowScene() != nil
            || UIApplication.shared.connectedScenes.contains { scene in
                guard let windowScene = scene as? UIWindowScene else { return false }
                return Self.isExternalDisplayRole(windowScene.session.role)
            }
    }

    private func beginBackgroundPresentationTask() {
        guard backgroundTaskID == .invalid else { return }
        backgroundTaskID = UIApplication.shared.beginBackgroundTask(
            withName: "EclipseExternalPresentation"
        ) { [weak self] in
            self?.endBackgroundPresentationTask()
        }
        // End shortly — only needed to ride out the suspend transition.
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            self?.endBackgroundPresentationTask()
        }
    }

    private func endBackgroundPresentationTask() {
        guard backgroundTaskID != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTaskID)
        backgroundTaskID = .invalid
    }

    /// Scans connected scenes and attaches a TV window when an external role is present.
    /// Safe to call often (app active, presenting camera/web, scene activate).
    ///
    /// Never tears down an existing attachment on a miss — scene activation races used
    /// to call this, clear the window, and leave the UI thinking AirPlay was gone.
    func refreshConnection() {
        logConnectedScenes()

        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene,
                  Self.isExternalDisplayRole(windowScene.session.role) else {
                continue
            }
            attach(to: windowScene)
            return
        }

        if let windowScene = extraScreenWindowScene() {
            attach(to: windowScene)
            return
        }

        // Keep a still-valid attachment if our window's scene is connected.
        if let window = externalWindow,
           let windowScene = window.windowScene,
           UIApplication.shared.connectedScenes.contains(windowScene),
           let root = window.rootViewController as? PresentationViewController {
            window.isHidden = false
            markConnected(presentationVC: root)
        }
    }

    /// True for AirPlay / HDMI scene roles (interactive and non-interactive).
    nonisolated static func isExternalDisplayRole(_ role: UISceneSession.Role) -> Bool {
        if role == .windowExternalDisplayNonInteractive { return true }
        return role.rawValue.localizedCaseInsensitiveContains("ExternalDisplay")
    }

    /// Scene for a connected screen that isn't the phone (AirPlay / HDMI).
    private func extraScreenWindowScene() -> UIWindowScene? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { scene in
                Self.canBeExtraScreenRole(scene.session.role)
                    && scene.screen !== UIScreen.main
            }
    }

    /// Roles the "some other screen" fallback may treat as a TV. The app's own
    /// interface (`.windowApplication`) never is one, whatever screen it is on:
    /// on an iPhone Duo the open inner screen is not `UIScreen.main`, and the
    /// fallback used to lay the TV picture over the app itself.
    nonisolated static func canBeExtraScreenRole(_ role: UISceneSession.Role) -> Bool {
        role != .windowApplication && !role.rawValue.contains("CarPlay")
    }

    // MARK: - Presentation

    /// Current playback time of the AirPlay library video matching `itemId`, if any.
    func currentVideoPlaybackTime(forItemId itemId: String) -> TimeInterval? {
        guard let lastSource,
              case .video(let url, _, _) = lastSource.content,
              AirPlayVideoTransport.url(
                url,
                matchesItemId: itemId,
                localURL: LocalMediaStore.shared.localURL(forId: itemId)
              ),
              let player = presentationVC?.player
        else { return nil }
        let seconds = CMTimeGetSeconds(player.currentTime())
        guard seconds.isFinite, seconds > 0 else { return nil }
        return seconds
    }

    /// Seek offset of the last presented library video matching `itemId`.
    ///
    /// Available even with no display attached (Practice Mode hero playback).
    func lastPresentedVideoStartAt(forItemId itemId: String) -> TimeInterval {
        guard let lastSource,
              case .video(let url, _, _) = lastSource.content,
              AirPlayVideoTransport.url(
                url,
                matchesItemId: itemId,
                localURL: LocalMediaStore.shared.localURL(forId: itemId)
              )
        else { return 0 }
        return lastSource.videoStartAt
    }

    /// AirPlay library-video player when a video is live on the external display.
    var libraryVideoPlayer: AVPlayer? {
        guard isConnected, case .video = lastSource?.content else { return nil }
        return presentationVC?.player
    }

    /// Presentation host for AirPlay library-video transport. Nil when disconnected.
    var libraryVideoPresentation: PresentationViewController? {
        guard libraryVideoPlayer != nil else { return nil }
        return presentationVC
    }

    /// Presentation host when a YouTube / Vimeo embed is live.
    var webVideoPresentation: PresentationViewController? {
        guard isConnected, case .webVideo = lastSource?.content else { return nil }
        return presentationVC
    }

    /// Parks resume state when AirPlay leaves a library video for different content.
    private func parkLeavingVideoIfNeeded(
        replacing previous: PresentationSource?,
        with next: PresentationSource
    ) {
        guard let previous,
              case .video(let url, _, _) = previous.content
        else { return }
        // Same file again (e.g. mute/loop rebuild) — keep playing, don't park.
        if case .video(let nextURL, _, _) = next.content, nextURL == url { return }
        let itemId = TVLibraryStore.shared.items.first(where: { item in
            guard item.isVideo else { return false }
            if let local = LocalMediaStore.shared.localURL(forId: item.id) {
                return local == url
            }
            return url.lastPathComponent == item.id
        })?.id ?? url.lastPathComponent
        VideoResumeStore.shared.parkLeavingVideoIfNeeded(itemId: itemId)
    }

    /// Updates the external display with `source`. A no-op visually when no display is
    /// connected, but the source is remembered and applied as soon as one connects.
    /// Non-overlay sources tear down any active camera/web overlay.
    /// Clears joined sticky state unless `asJoined` is true.
    func present(_ source: PresentationSource, asJoined: Bool = false) {
        present(source, asJoined: asJoined, preservingCameraOverlay: false)
    }

    /// - Parameter preservingCameraOverlay: Keeps a live camera overlay alive under the
    ///   new source. Only a blackout uses this: it is temporary, and `endBlackout`
    ///   restores camera by re-presenting it, which reaches `beginOverlay` — that restores
    ///   state but cannot restart a stopped capture session, so tearing the camera down
    ///   here brings it back as a dead feed with the phone UI already told camera ended.
    ///   Web and PDF overlays are still torn down, since `endBlackout` rebuilds those and
    ///   a retained `WKWebView` would hold a content process for the whole blackout.
    /// - Parameter liveOverlayId: Bookmark / document that owns the incoming source.
    ///   It is adopted as part of the swap rather than by the caller afterwards —
    ///   the swap notifies observers synchronously, and those observers repaint the
    ///   grid from `ShowProgramResolver`.
    private func present(
        _ source: PresentationSource,
        asJoined: Bool,
        preservingCameraOverlay: Bool,
        liveOverlayId: UUID? = nil
    ) {
        refreshConnection()
        // Capture mid-play leave before teardown — skip blackout (temporary blank).
        if source.content != .black {
            parkLeavingVideoIfNeeded(replacing: lastSource, with: source)
        }
        isJoinedLive = asJoined
        // Any non-black present supersedes a pending blackout restore.
        if source.content != .black {
            blackoutRestore = nil
        }
        AudioAmbientPolicy.applyYieldIfNeeded(for: source)
        // Anything that is not an embed drops the web-video card; a direct file
        // re-adopts `liveOverlayId` below, and a restore keeps the prior id.
        if case .webVideo = source.content {} else {
            liveWebVideoPageId = nil
        }
        switch source.content {
        case .video(let url, _, _):
            PresentationPrewarmer.shared.prewarm(url: url)
        default:
            PresentationPrewarmer.shared.clear()
        }
        // Before the overlay switch, because that switch announces the outgoing
        // overlay's end and those observers read `lastSource` to decide what is on
        // program. `WebOverlayReclaim` is the one that matters: the browser closes
        // on that very notification, and a navigation committing on the way out
        // asks whether it may restore its page. Answering from the source being
        // replaced let a website take program back from the slideshow that had
        // just replaced it — which is the two-red-strokes report, and exactly what
        // that guard exists to refuse.
        lastSource = source
        switch source.content {
        case .camera:
            beginOverlay(.camera, liveId: nil)
            parkedCameraStill = nil
        case .web(let url):
            beginOverlay(.web(url), liveId: liveOverlayId)
        case .webVideo(let link):
            beginOverlay(.webVideo(link), liveId: liveOverlayId)
        case .pdf(let url):
            beginOverlay(.pdf(url), liveId: liveOverlayId)
        case .countdown:
            beginOverlay(.countdown, liveId: nil)
        case .prompter:
            beginOverlay(.prompter, liveId: nil)
        default:
            // A direct-file web video is plain video, not an overlay, but the card
            // that owns it is still program — so it adopts the id as part of the
            // teardown, for the same reason an overlay does.
            let adopted: UUID?
            if case .video = source.content {
                adopted = liveOverlayId
            } else {
                adopted = nil
            }
            if let current = overlaySource,
               !(preservingCameraOverlay && current == .camera) {
                endOverlay(notify: true, adoptingWebVideoId: adopted)
            } else if let adopted {
                liveWebVideoPageId = adopted
            }
        }
        presentationVC?.show(source)
        applyBlankCover()
        updateIdleTimer()
    }

    /// Presents a joined-album item and keeps it sticky after the Join browser closes.
    func presentJoined(_ source: PresentationSource) {
        present(source, asJoined: true)
    }

    /// Drops joined sticky state without changing what's on screen.
    func clearJoinedLive() {
        isJoinedLive = false
    }

    /// Re-asserts AirPlay camera rotation after the phone or iPad turns.
    ///
    /// Program stays Vertical or Landscape as configured; the picture inside rotates
    /// so subjects stay upright (a mismatched hold is an upright crop, not sideways).
    func syncLiveCameraOrientation() {
        guard isCameraLive else { return }
        presentationVC?.syncCameraToDisplayModeOrientation()
    }

    /// Starts presenting the live camera (AirPlay when a display is attached).
    ///
    /// If still-parked, resumes the live feed — callers that want the camera
    /// (phone UI open / re-open) should never leave output stuck on a still.
    func presentCamera() {
        if isCameraParkedOnStill {
            resumeCameraFromStillPark()
            return
        }
        present(.camera)
    }

    /// Starts presenting the countdown clock (AirPlay when a display is attached).
    func presentCountdown() {
        present(.countdown)
    }

    /// Starts presenting the Prompter script (AirPlay when a display is attached).
    func presentPrompter() {
        present(.prompter)
    }

    /// Parks on a still without ending camera mode or stopping the session.
    ///
    /// AirPlay shows the still when a display is attached. The phone camera
    /// viewfinder stays on the live camera either way.
    func parkCameraOnStill(
        _ source: PresentationSource,
        kind: CameraParkedStill
    ) {
        guard isCameraModeActive else { return }
        parkedCameraStill = kind
        AudioAmbientPolicy.applyYieldIfNeeded(for: source)
        lastSource = source
        if isConnected {
            refreshConnection()
            presentationVC?.show(source)
            updateIdleTimer()
        }
    }

    /// Ends camera overlay and leaves Show Background as the live source.
    ///
    /// Used when the user closes Camera while parked on Background so the
    /// Show grid's Background tile takes the blue live stroke.
    func commitCameraParkToBackground() {
        guard CameraStillRibbon.shouldCommitToBackground(parked: parkedCameraStill),
              let source = LogoStore.shared.presentationSource
        else { return }
        lastSource = source
        parkedCameraStill = nil
        endOverlay(notify: false)
        AudioAmbientPolicy.applyYieldIfNeeded(for: source)
        if isConnected {
            refreshConnection()
            presentationVC?.show(source)
        }
        updateIdleTimer()
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }

    /// Restores live camera after `parkCameraOnStill(_:kind:)`.
    func resumeCameraFromStillPark() {
        guard isCameraParkedOnStill else { return }
        parkedCameraStill = nil
        guard isCameraModeActive else { return }
        let source = PresentationSource.camera
        AudioAmbientPolicy.applyYieldIfNeeded(for: source)
        lastSource = source
        if isConnected {
            refreshConnection()
            presentationVC?.show(source)
            updateIdleTimer()
        }
    }

    /// Camera overlay cannot survive a real AirPlay drop (the preview layer is gone).
    ///
    /// Drop `.camera` as the reconnect source so a new display does not attach
    /// camera without overlay state and steal the phone preview layer.
    func dropCameraOverlayAfterDisconnect() {
        guard overlaySource == .camera else { return }
        if lastSource?.content == .camera {
            lastSource = nil
        }
        overlaySource = nil
        parkedCameraStill = nil
    }

    /// Starts presenting a web page on the external display.
    /// - Parameter pageId: Saved bookmark id so the home tile stays live after the
    ///   phone browser is closed (and after in-page navigation changes the URL).
    func presentWeb(_ url: URL, pageId: UUID? = nil) {
        present(
            .web(url),
            asJoined: false,
            preservingCameraOverlay: false,
            liveOverlayId: pageId
        )
    }

    /// Starts presenting a YouTube / Vimeo embed or a direct media URL.
    ///
    /// - Parameter pageId: Saved bookmark id so the Show tile stays live.
    func presentWebVideo(_ link: WebVideoLink, pageId: UUID? = nil) {
        let source: PresentationSource
        switch link {
        case .directFile(let url):
            source = .video(
                url, isLooping: false, isMuted: false,
                fill: pageId.map { MediaFitSettings.isFill(forId: $0.uuidString) } ?? false
            )
        case .youTube, .vimeo:
            source = .webVideo(link)
        }
        present(
            source,
            asJoined: false,
            preservingCameraOverlay: false,
            liveOverlayId: pageId
        )
    }

    /// Whether the live video link fills (and crops to) the panel; Fit by default.
    var isLiveWebVideoFill: Bool {
        liveWebVideoPageId.map { MediaFitSettings.isFill(forId: $0.uuidString) } ?? false
    }

    /// Reframes the live video link after its Fit / Fill changed, without restarting it.
    func refreshLiveWebVideoFit() {
        guard isWebVideoLive, let source = lastSource else { return }
        let fill = isLiveWebVideoFill
        switch source.content {
        case .webVideo:
            presentationVC?.setWebVideoFill(fill)
        case .video(let url, let isLooping, let isMuted):
            lastSource = .video(
                url, isLooping: isLooping, isMuted: isMuted,
                startAt: source.videoStartAt, autoplay: source.videoAutoplay, fill: fill
            )
            presentationVC?.playerLayer?.videoGravity =
                PresentationViewController.videoGravity(fill: fill)
        default:
            break
        }
    }

    /// Whether a web-video card is the active presentation source.
    var isWebVideoLive: Bool {
        if case .webVideo = overlaySource { return true }
        if liveWebVideoPageId != nil, case .video = lastSource?.content {
            return true
        }
        if case .webVideo = lastSource?.content { return true }
        return false
    }

    /// Starts presenting a PDF on the external display.
    /// - Parameter documentId: Saved id so the home tile stays live after the
    ///   phone reader is closed.
    func presentPDF(_ url: URL, documentId: UUID? = nil) {
        // A different document starts at the default view; the same one keeps
        // where it was left.
        if documentId == nil || documentId != livePDFDocumentId {
            pdfViewState = PDFLiveViewState()
        }
        present(
            .pdf(url),
            asJoined: false,
            preservingCameraOverlay: false,
            liveOverlayId: documentId
        )
    }

    /// Puts the network PTZ camera's live picture on the external display. A plain
    /// source (not an overlay): presenting it tears any overlay down like a still does.
    func presentPTZCamera() {
        present(PresentationSource(content: .ptzCamera))
    }

    /// Whether the PTZ camera's picture is what the external display shows.
    var isPTZCameraLive: Bool {
        lastSource?.content == .ptzCamera
    }

    /// Whether Blackout's blank is what the external display shows.
    var isBlankPresented: Bool {
        lastSource?.content == .black
    }

    /// Presents a solid black screen on the external display.
    func presentBlack() {
        beginBlackout()
    }

    /// Blanks AirPlay, remembering the prior source for `endBlackout()`.
    ///
    /// No-op when already black so a second tap does not rebuild the transition.
    func beginBlackout() {
        if case .black = lastSource?.content { return }
        if blackoutRestore == nil {
            if let last = lastSource, last.content != .black {
                blackoutRestore = BlackoutRestore(
                    source: parkedVideoSource(last),
                    joined: isJoinedLive,
                    webPageId: liveWebPageId ?? liveWebVideoPageId,
                    pdfDocumentId: livePDFDocumentId
                )
            } else if let provided = currentSourceProvider?(), provided.content != .black {
                blackoutRestore = BlackoutRestore(
                    source: parkedVideoSource(provided),
                    joined: false,
                    webPageId: liveWebPageId ?? liveWebVideoPageId,
                    pdfDocumentId: livePDFDocumentId
                )
            }
        }
        present(.black, asJoined: false, preservingCameraOverlay: true)
    }

    /// Whether output is black (Blackout or a black end card); template and
    /// media overlays hide while it is.
    var isBlackLive: Bool {
        if case .black = lastSource?.content { return true }
        return false
    }

    /// What ending Blackout would bring back (nil when nothing was live before it).
    var blackoutHeldSource: PresentationSource? {
        blackoutRestore?.source
    }

    /// Forgets what Blackout would restore, so something else can follow it.
    ///
    /// A cued item goes live straight from black; restoring the old source first
    /// would flash it on the projector for a frame.
    func discardBlackoutRestore() {
        blackoutRestore = nil
    }

    /// Restores the source captured by `beginBlackout()`, or clears to idle.
    ///
    /// - Parameter videoStartAt: Where a held library video comes back (paused),
    ///   when the operator scrubbed it on the phone during Blackout.
    func endBlackout(videoStartAt: TimeInterval? = nil) {
        let restore = blackoutRestore
        blackoutRestore = nil
        guard let restore else {
            restoreCurrentSource()
            return
        }
        switch restore.source.content {
        case .web(let url):
            presentWeb(url, pageId: restore.webPageId)
        case .webVideo(let link):
            presentWebVideo(link, pageId: restore.webPageId)
        case .pdf(let url):
            presentPDF(url, documentId: restore.pdfDocumentId)
        case .black:
            clear()
        case .video:
            let source = videoStartAt.map { restore.source.pausingVideo(at: $0) }
                ?? parkedVideoSource(restore.source)
            present(source, asJoined: restore.joined)
        default:
            present(parkedVideoSource(restore.source), asJoined: restore.joined)
        }
    }

    /// Library video returns paused at the current frame; other sources are unchanged.
    private func parkedVideoSource(_ source: PresentationSource) -> PresentationSource {
        guard case .video = source.content else { return source }
        let startAt = AirPlayVideoTransport.parkedStartTime(
            player: presentationVC?.player,
            fallback: source.videoStartAt
        )
        return source.pausingVideo(at: startAt)
    }

    /// Stops the camera session and restores the library live item when available.
    func stopCameraAndRestoreLibrary() {
        endOverlay(notify: false)
        restoreLibraryOrIdle()
    }

    /// Stops web presentation and restores the library live item when available.
    func stopWebAndRestoreLibrary() {
        endOverlay(notify: true)
        restoreLibraryOrIdle()
    }

    /// Stops PDF presentation and restores the library live item when available.
    func stopPDFAndRestoreLibrary() {
        endOverlay(notify: true)
        restoreLibraryOrIdle()
    }

    /// Ends web output owned by a bookmark that is being deleted, so the audience is
    /// not left on a website or video link the phone no longer has. Covers the web
    /// overlay, YouTube / Vimeo embeds, and direct-file playback. No-op otherwise.
    func stopWebIfLive(pageId: UUID) {
        let ownsOverlay = isWebLive && liveWebPageId == pageId
        let ownsVideo = isWebVideoLive && liveWebVideoPageId == pageId
        guard ownsOverlay || ownsVideo else { return }
        stopWebAndRestoreLibrary()
    }

    /// Ends the library item on screen after the phone deleted it.
    ///
    /// `currentSourceProvider` must already have dropped the item so the fallback
    /// cannot hand it back. No-op while an overlay or a joined album item owns the
    /// screen: the deleted item is not what the audience sees, and the remembered
    /// source is that overlay, not the item.
    func endDeletedLibraryItem() {
        guard !isOverlayLive, !isJoinedLive else { return }
        restoreLibraryOrIdle()
    }

    /// Clears overlays and falls back to Screensaver (never a grey idle while connected).
    func clear() {
        if overlaySource != nil {
            endOverlay(notify: true)
        }
        isJoinedLive = false
        lastSource = nil
        if let source = resolvedPresentationSource() {
            present(source)
        } else {
            presentationVC?.showIdle()
            applyBlankCover()
            updateIdleTimer()
        }
    }

    /// Re-presents the live item from `currentSourceProvider`, or Screensaver.
    /// No-op while a joined album item is sticky-live.
    func restoreCurrentSource() {
        if isJoinedLive, let lastSource {
            present(lastSource, asJoined: true)
            return
        }
        switch overlaySource {
        case .camera:
            present(.camera)
        case .web(let url):
            present(.web(url))
        case .webVideo(let link):
            present(.webVideo(link))
        case .pdf(let url):
            present(.pdf(url))
        case .countdown:
            present(.countdown)
        case .prompter:
            present(.prompter)
        case .none:
            if let source = resolvedPresentationSource() {
                present(source)
            } else {
                presentationVC?.showIdle()
                updateIdleTimer()
            }
        }
    }

    // MARK: - Web Preview Forwarders

    /// Loads a navigated URL on the external web view without ending the overlay.
    ///
    /// Restores a dropped web overlay, but never takes program from whatever
    /// replaced this page — see `WebOverlayReclaim`.
    /// - Parameter pageId: Optional bookmark id when the in-browser site identity changes.
    func loadWeb(url: URL, pageId: UUID? = nil) {
        guard case .web = overlaySource else {
            guard WebOverlayReclaim.allowsRestore(lastContent: lastSource?.content)
            else { return }
            presentWeb(url, pageId: pageId)
            return
        }
        overlaySource = .web(url)
        lastSource = .web(url)
        if let pageId {
            liveWebPageId = pageId
        }
        presentationVC?.loadWeb(url: url)
    }

    /// Mirrors the phone browser's zoom and position onto the external web view.
    func setWebViewport(_ viewport: WebViewportMirror) {
        presentationVC?.setWebViewport(viewport)
    }

    /// Reloads the external web page.
    func reloadWeb() {
        presentationVC?.reloadWeb()
    }

    /// Scrolls the external web page to the top.
    func scrollWebToTop() {
        presentationVC?.scrollWebToTop()
    }

    /// Moves the same scrolling panel on the AirPlay page as on the phone.
    func syncWebScroll(_ event: EclipseWebScrollSync.Event) {
        presentationVC?.applyWebScrollSync(event)
    }

    /// Mirrors an HTML5 media play/pause/seek event onto the AirPlay WebView.
    func syncWebMedia(_ event: EclipseWebMediaSync.Event) {
        presentationVC?.applyWebMediaSync(event)
    }

    // MARK: - PDF Preview Forwarders

    /// Records how the phone shows the live PDF and makes the TV match it.
    /// Layout (two pages or one) goes first, since zoom and scroll depend on it.
    func setPDFViewState(_ state: PDFLiveViewState) {
        let previous = pdfViewState
        pdfViewState = state
        guard let vc = presentationVC else { return }
        if previous.isTwoUp != state.isTwoUp {
            vc.setPDFTwoUp(state.isTwoUp)
        }
        vc.applyPDFViewState(state)
    }

    /// Relayouts the external PDF view after Display Mode changes.
    func reloadPDFLayout() {
        presentationVC?.applyPDFLayout()
    }

    // MARK: - Connection Helpers

    private func markConnected(presentationVC: PresentationViewController) {
        let wasConnected = isConnected
        let hostChanged = self.presentationVC !== presentationVC
        self.presentationVC = presentationVC
        isConnected = true

        // Re-attach while already connected is common (`present` → `refreshConnection`).
        // Re-showing + posting every time re-enters the grid observer → `present` again
        // (stack overflow on HDMI/AirPlay connect). Only seed content / notify on edges.
        if !wasConnected || hostChanged {
            presentationVC.loadViewIfNeeded()
            if let source = resolvedPresentationSource() {
                // Avoid re-entering beginOverlay when already presenting this source.
                lastSource = source
                presentationVC.showIfNeeded(source)
            } else {
                presentationVC.showIdle()
            }
            updateIdleTimer()
        }

        guard !wasConnected else { return }
        logger.info("External display connected")
        // Activate once on connect so video transitions don't pay setActive latency.
        PresentationAudioSession.activateIfNeeded(muted: false)
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }

    /// Remembered source, grid live item, or bundled Screensaver — never nil when the
    /// Screensaver video is in the bundle.
    private func resolvedPresentationSource() -> PresentationSource? {
        if let lastSource { return lastSource }
        if let provided = currentSourceProvider?() { return provided }
        return ScreensaverStore.presentationSource
    }

    private func logConnectedScenes() {
        let roles = UIApplication.shared.connectedScenes.map { scene -> String in
            guard let windowScene = scene as? UIWindowScene else {
                return String(describing: type(of: scene))
            }
            return windowScene.session.role.rawValue
        }
        logger.debug("Connected scenes: \(roles.joined(separator: ", "), privacy: .public)")
    }

    // MARK: - Overlay Helpers

    /// Swaps the live overlay to `next`, publishing it before the old one goes.
    ///
    /// `tearDown` and `notifyOverlayEnd` run their observers synchronously, and those
    /// observers repaint the Show grid from `ShowProgramResolver`. Ending the outgoing
    /// overlay first left a window where `overlaySource` still named the outgoing kind
    /// while `clearLiveOverlayId` had already dropped the id that claimed it: the
    /// resolver saw an overlay no store owned and painted *every* tile dark, and the
    /// incoming tile only recovered if a later reload happened to land. Publishing
    /// `next` (and the id that owns it) first means no observer can see a torn program.
    ///
    /// - Parameter liveId: Bookmark / document id the incoming overlay is live as.
    ///   Nil leaves the current id alone, which is what a same-kind reload wants.
    private func beginOverlay(_ next: OverlaySource, liveId: UUID?) {
        let previous = overlaySource
        if case .camera = next {} else {
            parkedCameraStill = nil
        }
        overlaySource = next
        assignLiveOverlayId(liveId, for: next)
        guard let previous, previous != next else { return }
        // web→web / pdf→pdf: swap content in `show` without telling the phone UI the
        // overlay ended (that would dismiss the browser/reader).
        guard !Self.isSameOverlayKind(previous, next) else { return }
        tearDown(previous)
        clearLiveOverlayId(for: previous)
        notifyOverlayEnd(previous)
    }

    /// Whether both overlays are the same content kind (URL may differ).
    private static func isSameOverlayKind(_ a: OverlaySource, _ b: OverlaySource) -> Bool {
        switch (a, b) {
        case (.web, .web), (.webVideo, .webVideo), (.pdf, .pdf),
             (.camera, .camera), (.countdown, .countdown), (.prompter, .prompter):
            return true
        default:
            return false
        }
    }

    /// - Parameter adoptingWebVideoId: Card that owns the direct-file video replacing
    ///   this overlay. Adopted before `notify`, so an observer repainting the grid
    ///   never sees output with nothing claiming it.
    ///
    /// Output state moves on before `tearDown`, same as `beginOverlay`. Tearing
    /// down a countdown or Prompter posts its controller's change synchronously,
    /// and the grid repaints the hero from `isCountdownLive` / `isPrompterLive`
    /// right there. With the overlay still published it painted the frozen clock
    /// back, and countdown posts no end notice to repaint it again, so the hero
    /// stayed on the clock after a photo or video replaced it.
    private func endOverlay(notify: Bool, adoptingWebVideoId: UUID? = nil) {
        guard let current = overlaySource else { return }
        overlaySource = nil
        parkedCameraStill = nil
        clearLiveOverlayId(for: current)
        if let adoptingWebVideoId {
            liveWebVideoPageId = adoptingWebVideoId
        }
        tearDown(current)
        if notify {
            notifyOverlayEnd(current)
        }
        updateIdleTimer()
    }

    private func assignLiveOverlayId(_ id: UUID?, for source: OverlaySource) {
        guard let id else { return }
        switch source {
        case .web:
            liveWebPageId = id
        case .webVideo:
            liveWebVideoPageId = id
        case .pdf:
            livePDFDocumentId = id
        case .camera, .countdown, .prompter:
            break
        }
    }

    private func clearLiveOverlayId(for source: OverlaySource) {
        switch source {
        case .web:
            liveWebPageId = nil
        case .webVideo:
            liveWebVideoPageId = nil
        case .pdf:
            livePDFDocumentId = nil
        case .camera, .countdown, .prompter:
            break
        }
    }

    private func tearDown(_ source: OverlaySource) {
        switch source {
        case .camera:
            // A Show with a Camera card keeps capture running between cards, so
            // Camera → photo → Camera is a cut, not stop + reconfigure + start.
            // Otherwise it stops a moment later, not now: the screens letting go
            // of the camera would wait on the stop (`stopSessionAfterHandoff`).
            if keepsCameraSessionWarm?() != true {
                CameraManager.shared.stopSessionAfterHandoff()
            }
        case .web:
            // Kept hidden so returning to the site reuses the loaded page
            // (`installIncomingWeb`'s same-URL path) instead of a fresh load.
            presentationVC?.retireAfterHandoff(.web)
        case .webVideo:
            presentationVC?.retireAfterHandoff(.webVideo)
        case .pdf:
            presentationVC?.retireAfterHandoff(.pdf)
        case .countdown:
            // Retired first: ending posts a change the output must not redraw on.
            presentationVC?.retireAfterHandoff(.countdown)
            CountdownController.shared.endLive()
        case .prompter:
            presentationVC?.retireAfterHandoff(.prompter)
            PrompterController.shared.endLive()
        }
    }

    private func notifyOverlayEnd(_ source: OverlaySource) {
        switch source {
        case .camera:
            NotificationCenter.default.post(name: Self.cameraDidEndNotification, object: self)
        case .web, .webVideo:
            NotificationCenter.default.post(name: Self.webDidEndNotification, object: self)
        case .pdf:
            NotificationCenter.default.post(name: Self.pdfDidEndNotification, object: self)
        case .countdown:
            break
        case .prompter:
            NotificationCenter.default.post(name: Self.prompterDidEndNotification, object: self)
        }
    }

    private func restoreLibraryOrIdle() {
        lastSource = nil
        isJoinedLive = false
        if let source = resolvedPresentationSource() {
            present(source)
        } else {
            presentationVC?.showIdle()
            updateIdleTimer()
        }
    }

    private func updateIdleTimer() {
        // Keep the device awake while anything is live on the external display.
        // Camera Mode keeps a volunteer's phone awake for the whole event.
        UIApplication.shared.isIdleTimerDisabled =
            (isConnected && lastSource != nil) || CameraOperatorMode.keepsScreenAwake
    }
}
