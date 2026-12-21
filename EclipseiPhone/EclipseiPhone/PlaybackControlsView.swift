//
//  PlaybackControlsView.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

// PlaybackControlsView.swift
import UIKit

/// Remote transport controls overlaid on the live hero: skip back 10s, play/pause,
/// skip forward 10s, plus a scrubber with current-time / duration labels. Commands are
/// reported through closures; the host forwards them to the Apple TV. Incoming playback
/// status is applied via `update(isPlaying:currentTime:duration:)`.
final class PlaybackControlsView: UIView {

    /// How the transport is drawn.
    enum Style {
        /// Two rows on a dimmed panel, laid over the hero picture.
        case overlay
        /// One row with no panel, docked under the hero picture.
        case bar
    }

    /// Height of the one-row `bar` style.
    static let barHeight: CGFloat = 52
    /// Narrowest width the one-row `bar` style stays usable at.
    static let barMinimumWidth: CGFloat = 300

    let style: Style

    // MARK: - Callbacks

    var onTogglePlayPause: (() -> Void)?
    /// Relative skip in seconds (negative = backward).
    var onSkip: ((Double) -> Void)?
    /// Absolute seek target in seconds (fired when the user finishes scrubbing).
    var onSeek: ((Double) -> Void)?
    /// Any button press or finished scrub, so a host that hides the transport can
    /// keep it up while it is being used.
    var onUserActivity: (() -> Void)?

    /// True while a finger is on the scrubber.
    var isUserInteracting: Bool { isScrubbing }

    /// The video file on this phone that the transport is driving, if there is
    /// one. While set, dragging the scrubber shows a preview picture above the
    /// knob. Nil for anything the phone has no file for (YouTube / Vimeo links).
    var scrubPreviewURL: URL? {
        didSet {
            guard scrubPreviewURL != oldValue else { return }
            scrubFrames?.cancel()
            scrubFrames = nil
            hideScrubPreview()
        }
    }

    // MARK: - Subviews

    private let skipBackButton = UIButton(type: .system)
    private let playPauseButton = UIButton(type: .system)
    private let skipForwardButton = UIButton(type: .system)
    private let currentTimeLabel = UILabel()
    private let durationLabel = UILabel()
    private let slider = UISlider()

    // MARK: - State

    /// True while the user is dragging the scrubber, so incoming status updates don't
    /// fight the thumb position.
    private var isScrubbing = false
    private var scrubFrames: ScrubPreviewFrameSource?
    private(set) var scrubBubble: ScrubPreviewBubble?
    private var duration: Double = 0
    private var isPlaying = false

    /// Status updates from the TV only arrive a couple of times per second (and may be
    /// dropped), so we advance the scrubber locally between them. `anchorPosition` is the
    /// last position the TV reported; `anchorTimestamp` is the host clock time it landed.
    private var anchorPosition: Double = 0
    private var anchorTimestamp: CFTimeInterval = 0
    private var displayLink: CADisplayLink?

    private let skipInterval: Double = 10

    // MARK: - Init

    init(style: Style = .overlay) {
        self.style = style
        super.init(frame: .zero)
        setupViews()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        stopDisplayLink()
    }

    // MARK: - Setup

    private var skipSymbolConfig: UIImage.SymbolConfiguration {
        UIImage.SymbolConfiguration(pointSize: style == .bar ? 20 : 22, weight: .semibold)
    }

    private var playSymbolConfig: UIImage.SymbolConfiguration {
        UIImage.SymbolConfiguration(pointSize: style == .bar ? 24 : 30, weight: .bold)
    }

    private func setupViews() {
        if style == .overlay {
            backgroundColor = UIColor.black.withAlphaComponent(0.35)
            layer.cornerRadius = CornerRadii.standard
        }
        layer.masksToBounds = true

        configureControlButton(skipBackButton, systemName: "gobackward.10", config: skipSymbolConfig)
        configureControlButton(skipForwardButton, systemName: "goforward.10", config: skipSymbolConfig)
        configureControlButton(playPauseButton, systemName: "play.fill", config: playSymbolConfig)
        playPauseButton.accessibilityLabel = "Play/Pause"
        skipBackButton.accessibilityLabel = "Skip back 10 seconds"
        skipForwardButton.accessibilityLabel = "Skip forward 10 seconds"
        slider.accessibilityLabel = "Playback position"

        skipBackButton.addTarget(self, action: #selector(skipBackTapped), for: .touchUpInside)
        skipForwardButton.addTarget(self, action: #selector(skipForwardTapped), for: .touchUpInside)
        playPauseButton.addTarget(self, action: #selector(playPauseTapped), for: .touchUpInside)

        let buttonStack = UIStackView(arrangedSubviews: [skipBackButton, playPauseButton, skipForwardButton])
        buttonStack.axis = .horizontal
        buttonStack.alignment = .center
        buttonStack.distribution = .equalCentering
        buttonStack.translatesAutoresizingMaskIntoConstraints = false
        if style == .overlay {
            addSubview(buttonStack)
        }

        configureTimeLabel(currentTimeLabel)
        configureTimeLabel(durationLabel)
        currentTimeLabel.text = "0:00"
        durationLabel.text = "0:00"

        slider.minimumValue = 0
        slider.maximumValue = 1
        slider.minimumTrackTintColor = .accent
        slider.maximumTrackTintColor = UIColor.white.withAlphaComponent(0.4)
        slider.isContinuous = true
        slider.translatesAutoresizingMaskIntoConstraints = false
        slider.addTarget(self, action: #selector(sliderTouchDown), for: .touchDown)
        slider.addTarget(self, action: #selector(sliderValueChanged), for: .valueChanged)
        slider.addTarget(self, action: #selector(sliderTouchUp), for: [.touchUpInside, .touchUpOutside, .touchCancel])

        let scrubberStack = UIStackView(arrangedSubviews: [currentTimeLabel, slider, durationLabel])
        scrubberStack.axis = .horizontal
        scrubberStack.alignment = .center
        scrubberStack.spacing = 8
        scrubberStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scrubberStack)

        guard style == .overlay else {
            installBarLayout(buttonStack: buttonStack, scrubberStack: scrubberStack)
            return
        }

        NSLayoutConstraint.activate([
            buttonStack.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            Self.flexible(
                buttonStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 40)
            ),
            Self.flexible(
                buttonStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -40)
            ),

            scrubberStack.topAnchor.constraint(equalTo: buttonStack.bottomAnchor, constant: 8),
            Self.flexible(
                scrubberStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12)
            ),
            Self.flexible(
                scrubberStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12)
            ),
            scrubberStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)
        ])
    }

    /// One row: the three buttons, then elapsed time, scrubber and duration.
    private func installBarLayout(buttonStack: UIStackView, scrubberStack: UIStackView) {
        buttonStack.distribution = .fill
        buttonStack.spacing = 0
        buttonStack.setContentHuggingPriority(.required, for: .horizontal)
        for button in [skipBackButton, playPauseButton, skipForwardButton] {
            // Not required: the row has to survive a hero that is still 0pt wide.
            let width = button.widthAnchor.constraint(equalToConstant: 44)
            width.priority = .defaultHigh
            width.isActive = true
            button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        }

        let row = UIStackView(arrangedSubviews: [buttonStack, scrubberStack])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 6
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        // Pinned to the top, not centred: the bar opens and closes by its height,
        // and a centred row would slide while it does.
        let rowHeight = row.heightAnchor.constraint(equalToConstant: Self.barHeight)
        rowHeight.priority = .defaultHigh
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor),
            rowHeight,
            Self.flexible(row.leadingAnchor.constraint(equalTo: leadingAnchor)),
            Self.flexible(row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8))
        ])
    }

    /// Side insets that need width; yield when the live hero is still 0pt at launch.
    private static func flexible(_ constraint: NSLayoutConstraint) -> NSLayoutConstraint {
        constraint.priority = .defaultHigh
        return constraint
    }

    private func configureControlButton(_ button: UIButton, systemName: String, config: UIImage.SymbolConfiguration) {
        button.setImage(UIImage(systemName: systemName, withConfiguration: config), for: .normal)
        button.tintColor = .white
        switch systemName {
        case "gobackward.10": button.accessibilityLabel = "Skip back 10 seconds"
        case "goforward.10": button.accessibilityLabel = "Skip forward 10 seconds"
        case "play.fill", "pause.fill": button.accessibilityLabel = "Play/Pause"
        default: break
        }
    }

    private func configureTimeLabel(_ label: UILabel) {
        label.font = .monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        label.textColor = .white
        label.setContentHuggingPriority(.required, for: .horizontal)
    }

    // MARK: - Actions

    @objc private func playPauseTapped() {
        Haptics.impactLight()
        onTogglePlayPause?()
        onUserActivity?()
    }

    @objc private func skipBackTapped() {
        onSkip?(-skipInterval)
        onUserActivity?()
    }

    @objc private func skipForwardTapped() {
        onSkip?(skipInterval)
        onUserActivity?()
    }

    @objc private func sliderTouchDown() {
        isScrubbing = true
        stopDisplayLink()
        showScrubPreview()
    }

    @objc private func sliderValueChanged() {
        currentTimeLabel.text = Self.formatTime(Double(slider.value))
        updateScrubPreview()
    }

    @objc private func sliderTouchUp() {
        isScrubbing = false
        hideScrubPreview()
        let target = Double(slider.value)
        anchorPosition = target
        anchorTimestamp = CACurrentMediaTime()
        onSeek?(target)
        updateInterpolation()
        onUserActivity?()
    }

    // MARK: - Scrub Preview

    /// Puts the preview bubble in the window, above everything: the docked bar
    /// clips to its own 52pt row, and the hero above it clips too.
    private func showScrubPreview() {
        guard let url = scrubPreviewURL, duration > 0, let window else { return }
        if scrubFrames?.url != url {
            scrubFrames = ScrubPreviewFrameSource(url: url)
        }
        scrubBubble?.removeFromSuperview()
        let bubble = ScrubPreviewBubble()
        bubble.alpha = 0
        window.addSubview(bubble)
        scrubBubble = bubble
        updateScrubPreview()
        UIView.animate(withDuration: 0.12) { bubble.alpha = 1 }
    }

    private func updateScrubPreview() {
        guard let bubble = scrubBubble, let window else { return }
        let seconds = Double(slider.value)
        bubble.timeText = Self.formatTime(seconds)
        placeScrubBubble(bubble, in: window)
        scrubFrames?.requestFrame(at: seconds) { [weak self, weak bubble] image in
            guard let self, let bubble, bubble === self.scrubBubble,
                  let window = self.window else { return }
            bubble.show(image)
            self.placeScrubBubble(bubble, in: window)
        }
    }

    private func placeScrubBubble(_ bubble: ScrubPreviewBubble, in window: UIWindow) {
        let knob = slider.thumbRect(
            forBounds: slider.bounds,
            trackRect: slider.trackRect(forBounds: slider.bounds),
            value: slider.value
        )
        bubble.frame = ScrubPreviewLayout.frame(
            size: ScrubPreviewLayout.pictureSize(aspect: bubble.aspect),
            knob: slider.convert(knob, to: window),
            container: window.bounds.inset(by: window.safeAreaInsets)
        )
    }

    private func hideScrubPreview() {
        scrubFrames?.cancel()
        guard let bubble = scrubBubble else { return }
        scrubBubble = nil
        UIView.animate(withDuration: 0.12, animations: { bubble.alpha = 0 }, completion: { _ in
            bubble.removeFromSuperview()
        })
    }

    // MARK: - State Updates

    /// Where the video is now: the last reported position, moved on by the time
    /// since while it plays (the Screenshot button reads it).
    var currentPosition: Double {
        guard isPlaying else { return anchorPosition }
        let elapsed = CACurrentMediaTime() - anchorTimestamp
        let moved = anchorPosition + max(0, elapsed)
        return duration > 0 ? min(moved, duration) : moved
    }

    /// Applies playback state pushed from the Apple TV and re-anchors local interpolation.
    func update(isPlaying: Bool, currentTime: Double, duration: Double) {
        self.duration = duration
        self.isPlaying = isPlaying
        setPlayPauseSymbol(isPlaying: isPlaying)

        slider.isEnabled = duration > 0
        durationLabel.text = Self.formatTime(duration)

        anchorPosition = min(currentTime, max(duration, 0))
        anchorTimestamp = CACurrentMediaTime()

        // Don't override the thumb while the user is actively scrubbing.
        if !isScrubbing {
            applyPosition(anchorPosition)
        }
        updateInterpolation()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { hideScrubPreview() }
        updateInterpolation()
    }

    // MARK: - Local Interpolation

    /// Starts/stops the display link that advances the thumb between TV status updates.
    private func updateInterpolation() {
        let shouldRun = isPlaying && duration > 0 && !isScrubbing && window != nil
        shouldRun ? startDisplayLink() : stopDisplayLink()
    }

    fileprivate func interpolateTick() {
        guard isPlaying, !isScrubbing, duration > 0 else { return }
        let elapsed = CACurrentMediaTime() - anchorTimestamp
        let time = min(anchorPosition + elapsed, duration)
        applyPosition(time)
        if time >= duration { stopDisplayLink() }
    }

    private func startDisplayLink() {
        guard displayLink == nil else { return }
        let link = CADisplayLink(target: DisplayLinkProxy(target: self),
                                 selector: #selector(DisplayLinkProxy.tick))
        link.preferredFramesPerSecond = 12
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
    }

    private func applyPosition(_ time: Double) {
        slider.maximumValue = Float(max(duration, 0.1))
        slider.setValue(Float(min(time, max(duration, 0))), animated: false)
        currentTimeLabel.text = Self.formatTime(time)
    }

    private func setPlayPauseSymbol(isPlaying: Bool) {
        let symbol = isPlaying ? "pause.fill" : "play.fill"
        playPauseButton.setImage(UIImage(systemName: symbol, withConfiguration: playSymbolConfig), for: .normal)
    }

    // MARK: - Helpers

    private static func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded())
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }
}

/// Forwards `CADisplayLink` callbacks without the link retaining the controls view,
/// which would otherwise create a retain cycle that keeps the link alive.
private final class DisplayLinkProxy: NSObject {
    private weak var target: PlaybackControlsView?

    init(target: PlaybackControlsView) {
        self.target = target
    }

    @objc func tick() {
        target?.interpolateTick()
    }
}
