//
//  CameraLiveViewController+Chrome.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Preview / Live Chrome

extension CameraLiveViewController {

    /// Builds centered LIVE status pill (called from `viewDidLoad`).
    func setupPreviewChrome() {
        view.addSubview(goLiveButton)
        recordingTimerPillView.addSubview(recordingTimerLabel)
        view.addSubview(recordingTimerPillView)
        configureTapToGoLiveHint()
        view.addSubview(tapToGoLiveHintView)
        applyLiveBadgeAppearance()
    }

    /// Places Back · centered LIVE · Settings (safe-area aware).
    ///
    /// Stacked: the row sits in the band above the panel. Otherwise it overlays
    /// the panel's top edge.
    func layoutTopChromeInPanel() {
        let panel = panelView.convert(panelView.bounds, to: view)
        guard panel.width > 1, panel.height > 1 else { return }

        let inset: CGFloat = 18
        let controlSize = Self.chromeControlSize
        let rowY = stackedLayout?.header.minY
            ?? max(panel.minY + inset, view.safeAreaInsets.top + 8)
        let leading = max(panel.minX + inset, view.safeAreaInsets.left + 12)
        let trailing = min(
            panel.maxX - inset - controlSize,
            view.bounds.maxX - view.safeAreaInsets.right - 12 - controlSize
        )

        backButton.frame = CGRect(
            x: leading,
            y: rowY,
            width: controlSize,
            height: controlSize
        )

        settingsButton.frame = CGRect(
            x: trailing,
            y: rowY,
            width: controlSize,
            height: controlSize
        )
        savePresetButton.frame = settingsButton.frame.offsetBy(dx: -(controlSize + 12), dy: 0)

        // Fixed size for LIVE so the pill doesn't jump when chrome re-layouts.
        let goSize = CGSize(width: 78, height: 28)
        let goY = rowY + (controlSize - goSize.height) / 2
        goLiveButton.frame = CGRect(
            x: panel.midX - goSize.width / 2,
            y: goY,
            width: goSize.width,
            height: goSize.height
        )

        layoutTapToGoLiveHint(in: panel)
        layoutRecordingTimerPill(in: panel)
        view.bringSubviewToFront(tapToGoLiveHintView)
        view.bringSubviewToFront(backButton)
        view.bringSubviewToFront(goLiveButton)
        view.bringSubviewToFront(recordingTimerPillView)
        view.bringSubviewToFront(settingsButton)
        view.bringSubviewToFront(savePresetButton)
    }

    /// Builds photo + record + Flip + Frame (docked outside the Display Mode panel).
    func setupCaptureMocks() {
        shutterButton.translatesAutoresizingMaskIntoConstraints = true
        shutterButton.accessibilityLabel = "Record"
        view.addSubview(shutterButton)
        applyShutterAppearance(isRecording: false)

        photoButton.translatesAutoresizingMaskIntoConstraints = true
        photoButton.accessibilityLabel = "Take Photo"
        view.addSubview(photoButton)
        applyPhotoButtonAppearance()
        setupCaptureButtons()

        let symbol = UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)

        var flipConfig = UIButton.Configuration.plain()
        flipConfig.image = UIImage(
            systemName: "arrow.triangle.2.circlepath.camera",
            withConfiguration: symbol
        )
        flipConfig.baseForegroundColor = .white
        flipConfig.background.backgroundColor = UIColor.black.withAlphaComponent(0.45)
        flipConfig.cornerStyle = .capsule
        flipConfig.contentInsets = NSDirectionalEdgeInsets(
            top: 10, leading: 10, bottom: 10, trailing: 10
        )
        flipButton.configuration = flipConfig
        flipButton.accessibilityLabel = "Flip Camera"
        flipButton.translatesAutoresizingMaskIntoConstraints = true
        flipButton.isEnabled = CameraManager.shared.canFlipCamera
        flipButton.addTarget(
            self,
            action: #selector(flipButtonTapped),
            for: .touchUpInside
        )
        view.addSubview(flipButton)

        var frameConfig = UIButton.Configuration.plain()
        frameConfig.image = UIImage(
            systemName: "photo.on.rectangle.angled",
            withConfiguration: symbol
        )
        frameConfig.baseForegroundColor = .white
        frameConfig.background.backgroundColor = UIColor.black.withAlphaComponent(0.45)
        frameConfig.cornerStyle = .capsule
        frameConfig.contentInsets = NSDirectionalEdgeInsets(
            top: 10, leading: 10, bottom: 10, trailing: 10
        )
        frameButton.configuration = frameConfig
        frameButton.accessibilityLabel = "Pictures"
        frameButton.accessibilityHint =
            "Opens the frames and pictures you can put on the camera"
        frameButton.translatesAutoresizingMaskIntoConstraints = true
        frameButton.addTarget(
            self,
            action: #selector(frameButtonTapped),
            for: .touchUpInside
        )
        view.addSubview(frameButton)
    }

    /// Places Frame · photo · record · Flip in the outside dock (not over the preview).
    ///
    /// Portrait hold: bottom dock under the panel. Landscape hold: the same row
    /// turned with the phone, on whichever side the portrait bottom edge landed.
    func layoutBottomChromeInPanel() {
        let panel = panelView.convert(panelView.bounds, to: view)
        guard panel.width > 1, panel.height > 1 else { return }

        let edge = captureDockEdge
        switch edge {
        case .bottom:
            layoutVerticalCaptureChrome(panel: panel)
        case .left, .right:
            layoutLandscapeCaptureChrome(panel: panel, edge: edge)
        }

        view.bringSubviewToFront(frameButton)
        view.bringSubviewToFront(photoButton)
        view.bringSubviewToFront(shutterButton)
        view.bringSubviewToFront(flipButton)
        layoutThumbnails(panel: panel)

        updateShutterAccessibilityHint()
    }

    /// Frame · record · photo · Flip in a row in the bottom dock under the panel.
    private func layoutVerticalCaptureChrome(panel: CGRect) {
        let inset: CGFloat = 20
        let controlSize = Self.chromeControlSize
        let bottomPad = max(8, view.safeAreaInsets.bottom)
        let rowY = view.bounds.maxY - bottomPad - Self.shutterSize
        let sideY = rowY + (Self.shutterSize - controlSize) / 2

        shutterButton.frame = CGRect(
            x: panel.midX - Self.shutterSize / 2,
            y: rowY,
            width: Self.shutterSize,
            height: Self.shutterSize
        )
        photoButton.frame = Self.photoButtonFrame(
            shutterFrame: shutterButton.frame,
            dockEdge: .bottom
        )
        frameButton.frame = CGRect(
            x: panel.minX + inset,
            y: sideY,
            width: controlSize,
            height: controlSize
        )
        flipButton.frame = CGRect(
            x: panel.maxX - inset - controlSize,
            y: sideY,
            width: controlSize,
            height: controlSize
        )
        flipButton.transform = .identity
    }

    /// The capture controls in a column beside the panel.
    ///
    /// Flip and Frame trade places from the turned portrait row (owner's call,
    /// 2026-11-22): docked right (`.right`) Flip is lowest and Frame highest;
    /// docked left (`.left`) it is the reverse. Photo keeps its place by record.
    private func layoutLandscapeCaptureChrome(panel: CGRect, edge: CaptureDockEdge) {
        let inset: CGFloat = 20
        let controlSize = Self.chromeControlSize
        let pad = max(8, captureDockSafePad(for: edge))
        let colX = edge == .left
            ? view.bounds.minX + pad
            : view.bounds.maxX - pad - Self.shutterSize
        let sideX = colX + (Self.shutterSize - controlSize) / 2
        let topY = panel.minY + inset
        let bottomY = panel.maxY - inset - controlSize
        let frameY = edge == .left ? bottomY : topY
        let flipY = edge == .left ? topY : bottomY

        shutterButton.frame = CGRect(
            x: colX,
            y: panel.midY - Self.shutterSize / 2,
            width: Self.shutterSize,
            height: Self.shutterSize
        )
        photoButton.frame = Self.photoButtonFrame(
            shutterFrame: shutterButton.frame,
            dockEdge: edge
        )
        frameButton.frame = CGRect(
            x: sideX,
            y: frameY,
            width: controlSize,
            height: controlSize
        )
        flipButton.frame = CGRect(
            x: sideX,
            y: flipY,
            width: controlSize,
            height: controlSize
        )
        flipButton.transform = .identity
    }

    /// Photo shutter sits beside record on Flip's side (owner's call 2026-12-22,
    /// was Frame's side): right of it in the bottom row, below it in a left column,
    /// above it in a right column (the same row turned with the phone).
    static func photoButtonFrame(shutterFrame: CGRect, dockEdge: CaptureDockEdge) -> CGRect {
        let size = photoSize
        let gap = shutterPairGap
        switch dockEdge {
        case .bottom:
            return CGRect(
                x: shutterFrame.maxX + gap,
                y: shutterFrame.midY - size / 2,
                width: size,
                height: size
            )
        case .left:
            return CGRect(
                x: shutterFrame.midX - size / 2,
                y: shutterFrame.maxY + gap,
                width: size,
                height: size
            )
        case .right:
            return CGRect(
                x: shutterFrame.midX - size / 2,
                y: shutterFrame.minY - gap - size,
                width: size,
                height: size
            )
        }
    }

    /// Updates LIVE badge and shutter for preview vs AirPlay-live.
    func refreshLiveChrome() {
        // Going live hands the hardware preview layer to the TV — re-route the panel.
        updateLivePreviewSource()
        let recording = CameraManager.shared.isRecording
        applyLiveBadgeAppearance()
        refreshSavePresetButton()
        applyShutterAppearance(isRecording: recording)
        refreshFlipButtonEnabled()
        syncRecordingTimer()
        layoutTopChromeInPanel()
        layoutBottomChromeInPanel()
        stillRibbonView.reloadData()
        thumbGridView.reloadData()
        layoutOperatorChromeIfNeeded()
    }

    /// Whether AirPlay currently owns the camera overlay (including still park).
    var isAirPlayLive: Bool {
        ExternalDisplayManager.shared.isCameraModeActive
    }

    /// Styles the record button for idle vs recording.
    func applyShutterAppearance(isRecording: Bool) {
        var config = UIButton.Configuration.plain()
        config.cornerStyle = .capsule
        config.background.backgroundColor = .systemRed
        config.background.strokeColor = .white
        if isRecording {
            config.background.strokeWidth = 4
            // Stop square only when tapping this control will stop the clip.
            let alwaysLiveOwnsRecord =
                isAirPlayLive && ExternalOutputSettings.alwaysRecordWhenLive
            if !alwaysLiveOwnsRecord {
                let stop = UIImage.SymbolConfiguration(pointSize: 20, weight: .bold)
                config.image = UIImage(systemName: "stop.fill", withConfiguration: stop)
                config.baseForegroundColor = .white
            }
        } else {
            config.background.strokeWidth = 3
            config.image = nil
        }
        shutterButton.configuration = config
        shutterButton.accessibilityValue = isRecording ? "Recording" : "Idle"
    }

    /// Plain white round still shutter (no icon), distinct from red record.
    func applyPhotoButtonAppearance() {
        var config = UIButton.Configuration.plain()
        config.cornerStyle = .capsule
        config.background.backgroundColor = .white
        config.background.strokeColor = UIColor.white.withAlphaComponent(0.35)
        config.background.strokeWidth = 3
        photoButton.configuration = config
    }

    func updateShutterAccessibilityHint() {
        photoButton.accessibilityHint = "Takes a photo. Works while recording."
        if isAirPlayLive, ExternalOutputSettings.alwaysRecordWhenLive {
            shutterButton.accessibilityHint =
                "Recording starts with live. Tap the preview to stop live and recording."
            return
        }
        if CameraManager.shared.isRecording {
            shutterButton.accessibilityHint = "Stops recording."
        } else if isAirPlayLive {
            shutterButton.accessibilityHint =
                "Starts video recording. Tap the preview to stop live."
        } else {
            shutterButton.accessibilityHint = "Starts video recording."
        }
    }

    /// Flips front ↔ back camera.
    @objc func flipButtonTapped() {
        guard CameraManager.shared.canFlipCamera else { return }
        if CameraManager.shared.isRecording {
            showPresentationToast(
                "Stop recording to flip camera",
                centeredIn: panelView
            )
            return
        }
        Haptics.impactMedium()
        flipButton.isEnabled = false
        CameraManager.shared.flipCamera { [weak self] in
            self?.refreshFlipButtonEnabled()
        }
    }

    /// Flip stays available except while recording or when only one camera exists.
    func refreshFlipButtonEnabled() {
        let camera = CameraManager.shared
        let allowed = camera.canFlipCamera && !camera.isRecording
        flipButton.isEnabled = allowed
        flipButton.alpha = allowed ? 1 : 0.45
        flipButton.accessibilityHint = camera.isRecording
            ? "Unavailable while recording"
            : "Switches between the front and back cameras"
    }

    // MARK: - Private

    private func applyLiveBadgeAppearance() {
        let state = CameraLiveBadgeState.resolve(
            isCameraLive: ExternalDisplayManager.shared.isCameraLive,
            hasProgramOutput: LiveOutputRouting.showsHeroLiveBadge()
        )
        // Only LIVE gets a pill; the PRACTICE pill was removed from the camera header
        // (2026-11-15, owner request). Practice Mode is still shown elsewhere.
        goLiveButton.isHidden = state != .live
        goLiveButton.isUserInteractionEnabled = false
        guard state == .live else {
            goLiveButton.configuration = nil
            return
        }
        var config = UIButton.Configuration.filled()
        config.cornerStyle = .capsule
        config.contentInsets = NSDirectionalEdgeInsets(
            top: 4, leading: 10, bottom: 4, trailing: 10
        )
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer {
            var attrs = $0
            attrs.font = .systemFont(ofSize: 11, weight: .semibold)
            return attrs
        }
        config.baseForegroundColor = .white
        config.title = "LIVE"
        config.baseBackgroundColor = .liveStroke
        // The pulsing dot is the on-air tell.
        let dot = UIImage.SymbolConfiguration(pointSize: 5, weight: .bold)
        config.image = UIImage(systemName: "circle.fill", withConfiguration: dot)
        config.imagePadding = 4
        goLiveButton.accessibilityLabel = "Live"
        goLiveButton.accessibilityHint = nil
        goLiveButton.configuration = config
    }

    /// A pill shows only for the live camera feed, not a parked cutaway still.
    /// Only the LIVE state of `CameraLiveBadgeState` shows a pill.
    static func showsLiveBadge(isCameraLive: Bool) -> Bool { isCameraLive }

    /// Hint is shown on open (preview) and while a cutaway still is on program.
    static func showsTapToGoLiveHint(isCameraLive: Bool) -> Bool { !isCameraLive }

    /// Words on the header hint: only what a tap does (owner's call 2026-12-21,
    /// "something more simple"). What the TV shows is the blue card below, so the
    /// hint no longer names it ("TV shows Background · Tap for camera").
    static func tapToGoLiveHintTitle(parked: CameraParkedStill?, canGoLive: Bool) -> String {
        if parked != nil { return "Tap for Camera" }
        return canGoLive ? "Tap to Go Live" : "No TV Connected"
    }

    /// VoiceOver words for the hint, matching `tapToGoLiveHintTitle`.
    static func tapToGoLiveHintAccessibility(
        parked: CameraParkedStill?,
        canGoLive: Bool
    ) -> (label: String, hint: String?) {
        if parked != nil {
            return ("Back to camera", "Puts the live camera back on the TV")
        }
        return canGoLive
            ? ("Go LIVE", "Starts live camera on the TV")
            : ("Preview only", "Connect a TV to go live")
    }

    /// Builds the "Tap to Go Live" hint, a dark pill over the top of the picture
    /// (`layoutTapToGoLiveHint`).
    private func configureTapToGoLiveHint() {
        var config = UIButton.Configuration.filled()
        config.cornerStyle = .capsule
        config.baseForegroundColor = .white
        config.baseBackgroundColor = UIColor.black.withAlphaComponent(0.45)
        config.contentInsets = NSDirectionalEdgeInsets(
            top: 6, leading: 12, bottom: 6, trailing: 12
        )
        config.titleLineBreakMode = .byTruncatingTail
        config.title = "Tap to Go Live"
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer {
            var attrs = $0
            attrs.font = .systemFont(ofSize: 14, weight: .semibold)
            return attrs
        }
        tapToGoLiveHintView.configuration = config
        tapToGoLiveHintView.isUserInteractionEnabled = true
        // The longest wording has to fit between Back and the gear on a small phone.
        tapToGoLiveHintView.titleLabel?.adjustsFontSizeToFitWidth = true
        tapToGoLiveHintView.titleLabel?.minimumScaleFactor = 0.75
        tapToGoLiveHintView.accessibilityLabel = String(localized: "Go LIVE")
        tapToGoLiveHintView.accessibilityHint = "Starts live camera on AirPlay"
        tapToGoLiveHintView.accessibilityTraits = .button
        tapToGoLiveHintView.translatesAutoresizingMaskIntoConstraints = true
        tapToGoLiveHintView.addTarget(
            self,
            action: #selector(tapToGoLiveHintTapped),
            for: .touchUpInside
        )
    }

    /// Capsule elapsed-time pill, centered under the LIVE pill.
    ///
    /// Stacked keeps it inside the header band (`stackedTimerAllowance` reserves
    /// the room), so it tucks closer to LIVE than it does over the panel.
    private func layoutRecordingTimerPill(in panel: CGRect) {
        guard !recordingTimerPillView.isHidden else { return }
        let textSize = recordingTimerLabel.sizeThatFits(CGSize(width: 120, height: 36))
        let padX: CGFloat = 12
        let padY: CGFloat = 6
        let width = min(max(textSize.width + padX * 2, 56), panel.width - 32)
        let height = max(textSize.height + padY * 2, 28)
        recordingTimerPillView.layer.cornerRadius = height / 2
        recordingTimerPillView.clipsToBounds = true
        let y: CGFloat
        if !tapToGoLiveHintView.isHidden, stackedLayout == nil {
            y = tapToGoLiveHintView.frame.maxY + 4
        } else if goLiveButton.isHidden {
            y = goLiveButton.frame.minY
        } else {
            y = goLiveButton.frame.maxY + (stackedLayout == nil ? 8 : 4)
        }
        recordingTimerPillView.frame = CGRect(
            x: panel.midX - width / 2,
            y: y,
            width: width,
            height: height
        )
        recordingTimerLabel.frame = recordingTimerPillView.bounds.insetBy(dx: padX, dy: padY)
    }

    /// Keeps the hint's words in step with what the TV shows. Sets them only on a
    /// change, since this runs on every layout pass.
    private func refreshTapToGoLiveHintTitle() {
        let parked = ExternalDisplayManager.shared.parkedCameraStill
        let canGoLive = canGoLiveFromCamera
        let title = Self.tapToGoLiveHintTitle(parked: parked, canGoLive: canGoLive)
        guard tapToGoLiveHintView.configuration?.title != title else { return }
        tapToGoLiveHintView.configuration?.title = title
        let words = Self.tapToGoLiveHintAccessibility(parked: parked, canGoLive: canGoLive)
        tapToGoLiveHintView.accessibilityLabel = words.label
        tapToGoLiveHintView.accessibilityHint = words.hint
    }

    /// Puts the go-live hint over the top of the camera picture, centred (owner's
    /// call 2026-12-22: an overlay on the preview, not words in the header band;
    /// reverses 2026-11-26). Stacked, the header sits above the picture, so the
    /// hint goes just inside the panel's top edge; otherwise the header row
    /// already lies over the picture and the hint sits centred in that row.
    private func layoutTapToGoLiveHint(in panel: CGRect) {
        let show = Self.showsTapToGoLiveHint(
            isCameraLive: ExternalDisplayManager.shared.isCameraLive
        )
        tapToGoLiveHintView.isHidden = !show
        guard show else { return }
        refreshTapToGoLiveHintTitle()
        var size = tapToGoLiveHintView.intrinsicContentSize
        if size.width < 8 || size.height < 8 {
            size = tapToGoLiveHintView.sizeThatFits(
                CGSize(width: panel.width - 32, height: 44)
            )
        }
        let height = max(size.height, 30)
        let frame: CGRect
        if stackedLayout != nil {
            let width = max(min(size.width, panel.width - 32), 0)
            frame = CGRect(
                x: panel.midX - width / 2,
                y: panel.minY + Self.tapToGoLiveHintTopInset,
                width: width,
                height: height
            )
        } else {
            let gap: CGFloat = 8
            let rightEdge = savePresetButton.isHidden
                ? settingsButton.frame.minX
                : savePresetButton.frame.minX
            // Centred on the panel, like the LIVE pill, as wide as both sides allow.
            let room = 2 * min(panel.midX - backButton.frame.maxX, rightEdge - panel.midX)
                - 2 * gap
            let width = max(min(size.width, room), 0)
            frame = CGRect(
                x: panel.midX - width / 2,
                y: backButton.frame.midY - height / 2,
                width: width,
                height: height
            )
        }
        tapToGoLiveHintView.frame = frame
    }

    /// Gap between the top of the camera picture and the go-live hint (stacked).
    static let tapToGoLiveHintTopInset: CGFloat = 12
}
