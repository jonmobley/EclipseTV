//
//  LibraryThumbnailCell.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// Grid cell for home-library media or special tiles (Background, Camera, Web, Album).
final class LibraryThumbnailCell: UICollectionViewCell {

    static let reuseIdentifier = "LibraryThumbnailCell"

    // MARK: - Subviews

    /// Rounded media / tool surface (titles overlay the bottom with a fade).
    let cardView = UIView()
    private var frameOnBadgeIsLoaded = false

    /// "✓ ON" for a camera frame switched on (Show camera ribbon only).
    private lazy var frameOnBadge = CameraFrameOnBadge.install(in: cardView, inset: 8)
    /// Camera Roll mark (Library page only); built the first time a tile needs it.
    var cameraRollMark: CameraRollMarkView?
    let imageView = UIImageView()
    let placeholderIcon = UIImageView()
    let captionLabel = UILabel()
    /// The card's name on a line under the picture (Show grid and Library).
    let nameLabel = UILabel()
    /// True where names sit under the picture instead of on it; set at
    /// dequeue time, cleared on reuse. See `LibraryThumbnailCell+NameBelow`.
    var namesBelow = false {
        didSet { applyNamesBelow() }
    }
    var cardBottomToContent: NSLayoutConstraint!
    var cardBottomAboveName: NSLayoutConstraint!
    /// Set by the Show grid when the Show's Card Titles setting is off: every
    /// caption path keeps the title hidden (VoiceOver still reads it).
    var hidesCaptions = false
    /// Bottom fade under on-card titles (tools, Shows, websites).
    let captionScrimView = GradientView()
    /// Top-leading photo / video / slideshow / website / PDF glyph.
    let typeIconOverlay = ThumbnailTypeIconView()
    /// Last content type applied; visibility can hide the overlay without clearing this.
    var contentTypeIcon: ThumbnailTypeIcon?
    let durationLabel = PaddedLabel()
    /// True while the pill shows the muted-speaker glyph (a video with Mute on).
    private(set) var isMutedBadgeShown = false
    /// Large monospaced clock for Countdown tiles (set duration / remaining).
    let countdownTimeLabel = UILabel()
    private let unavailableBadge = PaddedLabel()
    /// Multi-select tick for the Add-to-Show picker and Show-grid select mode.
    let selectionBadge = UIImageView()
    /// Hides the last-frame freeze once the tile preview is painting.
    var cameraFreezeRevealGate: TilePreviewPaintGate?
    /// Clear overlay that hosts a pull-down menu (empty-Show Add tile).
    private let menuButton: UIButton = {
        let button = ScrollSafeMenuButton(type: .custom)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.isHidden = true
        return button
    }()
    /// Visible ⋯ control for Show media / Background (same idea as Recent Show tiles).
    let moreButton = ScrollSafeMenuButton(type: .system)
    /// Clears a parked mid-play leave without going live.
    let rewindButton = UIButton(type: .system)
    /// Nudged up when a caption sits under the glyph inside the card; 0 for + -only
    /// add tiles and for tiles whose name is drawn below the card.
    var placeholderCenterY: NSLayoutConstraint!
    var captionLeadingToCard: NSLayoutConstraint!
    var captionLeadingToRewind: NSLayoutConstraint!
    var captionTrailingToCard: NSLayoutConstraint!
    var captionTrailingToDuration: NSLayoutConstraint!
    var captionBottomToCard: NSLayoutConstraint!
    var captionCenterYToRewind: NSLayoutConstraint!
    /// Last media id painted; keeps art when a reload hits a transient cache miss.
    private var configuredMediaId: String?

    /// Last bitmap painted, before framing was applied to it.
    ///
    /// A cache-miss reload re-frames whatever it kept, so keeping the *framed* tile
    /// cropped an already-cropped bitmap a second time — the reload right after a
    /// reframe Save is exactly when the cache misses.
    private var configuredSourceImage: UIImage?

    /// Whether the card currently carries the live stroke.
    private var isLiveStroked = false
    private var idleBorderWidth: CGFloat = 0
    private var idleBorderColor: UIColor = .clear

    // MARK: - Init

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupViews()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Setup

    private func setupViews() {
        contentView.backgroundColor = .clear
        contentView.clipsToBounds = false

        cardView.backgroundColor = .secondarySystemBackground
        // Same radius as HomeShowTileCell so the two grid tiles read as one family.
        cardView.layer.applyContinuousCorner(radius: CornerRadii.card)
        cardView.clipsToBounds = true
        cardView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(cardView)

        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(imageView)

        placeholderIcon.tintColor = .tertiaryLabel
        placeholderIcon.contentMode = .scaleAspectFit
        placeholderIcon.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(placeholderIcon)

        captionScrimView.colors = GradientView.titleScrimColors
        captionScrimView.locations = [0, 0.55, 1]
        captionScrimView.isHidden = true
        captionScrimView.isUserInteractionEnabled = false
        captionScrimView.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(captionScrimView)

        captionLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        captionLabel.textColor = .white
        captionLabel.textAlignment = .left
        captionLabel.numberOfLines = 2
        captionLabel.lineBreakMode = .byTruncatingTail
        captionLabel.isHidden = true
        captionLabel.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(captionLabel)

        countdownTimeLabel.font = .monospacedDigitSystemFont(ofSize: 28, weight: .semibold)
        countdownTimeLabel.textColor = .white
        countdownTimeLabel.textAlignment = .center
        countdownTimeLabel.adjustsFontSizeToFitWidth = true
        countdownTimeLabel.minimumScaleFactor = 0.45  // "to 11:00 PM EST" (To Time) fits a tile
        countdownTimeLabel.numberOfLines = 1
        countdownTimeLabel.isHidden = true
        countdownTimeLabel.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(countdownTimeLabel)

        configurePill(durationLabel, background: UIColor.black.withAlphaComponent(0.6), textColor: .white)
        durationLabel.isHidden = true
        cardView.addSubview(durationLabel)

        configurePill(unavailableBadge, background: UIColor.black.withAlphaComponent(0.7), textColor: .white)
        unavailableBadge.text = "Unavailable"
        unavailableBadge.isHidden = true
        cardView.addSubview(unavailableBadge)

        selectionBadge.image = UIImage(
            systemName: "checkmark.circle.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .bold)
        )
        selectionBadge.tintColor = .accent
        // White inner disc so the tick reads over any thumbnail.
        selectionBadge.backgroundColor = .white
        selectionBadge.layer.cornerRadius = 11
        selectionBadge.clipsToBounds = true
        selectionBadge.isHidden = true
        selectionBadge.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(selectionBadge)

        cardView.addSubview(menuButton)
        installMoreButton()
        installRewindButton()
        installTypeIcon()
        installNameLabel()

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: contentView.topAnchor),
            cardBottomToContent,
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            cardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),

            imageView.topAnchor.constraint(equalTo: cardView.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: cardView.bottomAnchor),
            imageView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: cardView.trailingAnchor),

            placeholderIcon.centerXAnchor.constraint(equalTo: cardView.centerXAnchor),
            placeholderIcon.widthAnchor.constraint(equalToConstant: 36),
            placeholderIcon.heightAnchor.constraint(equalToConstant: 36),

            countdownTimeLabel.centerXAnchor.constraint(equalTo: cardView.centerXAnchor),
            countdownTimeLabel.centerYAnchor.constraint(
                equalTo: cardView.centerYAnchor, constant: -8
            ),
            countdownTimeLabel.leadingAnchor.constraint(
                greaterThanOrEqualTo: cardView.leadingAnchor, constant: 8
            ),
            countdownTimeLabel.trailingAnchor.constraint(
                lessThanOrEqualTo: cardView.trailingAnchor, constant: -8
            ),

            captionScrimView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor),
            captionScrimView.trailingAnchor.constraint(equalTo: cardView.trailingAnchor),
            captionScrimView.bottomAnchor.constraint(equalTo: cardView.bottomAnchor),
            captionScrimView.heightAnchor.constraint(
                equalTo: cardView.heightAnchor, multiplier: 0.42
            ),

            durationLabel.trailingAnchor.constraint(
                equalTo: cardView.trailingAnchor, constant: -8
            ),
            durationLabel.bottomAnchor.constraint(
                equalTo: cardView.bottomAnchor, constant: -8
            ),

            unavailableBadge.centerXAnchor.constraint(equalTo: cardView.centerXAnchor),
            unavailableBadge.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -8),

            selectionBadge.trailingAnchor.constraint(
                equalTo: cardView.trailingAnchor, constant: -8
            ),
            selectionBadge.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 8),
            selectionBadge.widthAnchor.constraint(equalToConstant: 22),
            selectionBadge.heightAnchor.constraint(equalToConstant: 22),

            menuButton.topAnchor.constraint(equalTo: cardView.topAnchor),
            menuButton.bottomAnchor.constraint(equalTo: cardView.bottomAnchor),
            menuButton.leadingAnchor.constraint(equalTo: cardView.leadingAnchor),
            menuButton.trailingAnchor.constraint(equalTo: cardView.trailingAnchor)
        ])
        placeholderCenterY = placeholderIcon.centerYAnchor.constraint(
            equalTo: cardView.centerYAnchor, constant: -10
        )
        placeholderCenterY.isActive = true
        captionLabel.setContentCompressionResistancePriority(
            .defaultLow, for: .horizontal
        )
        installCaptionLayoutConstraints()
    }

    private func configurePill(_ label: PaddedLabel, background: UIColor, textColor: UIColor) {
        label.font = .systemFont(ofSize: 12, weight: .bold)
        label.textColor = textColor
        label.backgroundColor = background
        label.layer.cornerRadius = 6
        label.layer.masksToBounds = true
        label.translatesAutoresizingMaskIntoConstraints = false
    }

    // MARK: - Configuration

    /// - Parameter isLocked: Live lock uses amber chrome.
    /// - Parameter showsTypeIcon: False for the live-slideshow ribbon (all stills).
    /// - Parameter thumbnailContentMode: Framing for the tile. Defaults to the
    ///   item's Screen Fit. Video honours Fit / Fill but never a custom crop.
    /// Bottom pill for a tile that has nothing to draw, saying why. Call after
    /// `configure`, which hides it again.
    func setMissingPictureNote(_ text: String) {
        unavailableBadge.text = text
        unavailableBadge.isHidden = false
        accessibilityLabel = [accessibilityLabel, text].compactMap { $0 }.joined(separator: ", ")
    }

    func configure(
        with item: LibraryItemDTO,
        thumbnail: UIImage?,
        isLive: Bool,
        isLocked: Bool = false,
        showsTypeIcon: Bool = true,
        thumbnailContentMode: UIView.ContentMode? = nil
    ) {
        // Under memory pressure `thumbnail(for:)` can briefly return nil after a
        // reload — keep the previous bitmap for the same item instead of flashing
        // the mountain / film placeholder.
        let retained = (configuredMediaId == item.id && thumbnail == nil)
            ? configuredSourceImage
            : nil
        let image = thumbnail ?? retained

        resetChrome()
        configuredMediaId = item.id
        configuredSourceImage = image
        // A video with no poster yet gets the same grey card as a photo: a black card
        // on the black page looked like a hole in the grid.
        cardView.backgroundColor = (item.isVideo && image != nil)
            ? .black
            : .secondarySystemBackground

        let fallback = thumbnailContentMode
            ?? MediaFitSettings.thumbnailContentMode(for: item)
        if item.isVideo {
            imageView.contentMode = fallback
            imageView.image = image
        } else {
            let framed = MediaFramingStore.framedStill(
                image, forId: item.id, fallback: fallback
            )
            imageView.contentMode = framed.contentMode
            imageView.image = framed.image
        }

        let isUnavailable = (item.isAvailable == false)
        let unavailableReason = UnavailableMediaReason.of(item)

        imageView.alpha = isUnavailable ? 0.35 : 1.0
        placeholderIcon.isHidden = image != nil
        placeholderIcon.image = UIImage(systemName: item.isVideo ? "film" : "photo")
        placeholderIcon.tintColor = .tertiaryLabel

        if showsTypeIcon, !isUnavailable {
            setTypeIcon(.media(isVideo: item.isVideo))
        }

        let isMuted = item.isVideo && (item.isMuted ?? false)
        isMutedBadgeShown = false
        if !isUnavailable, item.isVideo, item.duration > 0 || isMuted {
            let time = item.duration > 0 ? Self.formatDuration(item.duration) : nil
            if isMuted {
                durationLabel.attributedText = Self.mutedPillText(time: time, font: durationLabel.font)
                isMutedBadgeShown = true
            } else {
                durationLabel.attributedText = nil
                durationLabel.text = time
            }
            durationLabel.isHidden = false
            raiseDurationOverlay()
        }

        unavailableBadge.isHidden = !isUnavailable
        if isUnavailable {
            unavailableBadge.text = unavailableReason?.pillTitle ?? "Unavailable"
        }
        applyOverlayTitle(forId: item.id)
        setLive(isLive && !isUnavailable, isLocked: isLocked)
        var a11y = MediaTitleStore.title(forId: item.id) ?? item.name
        if item.isVideo {
            a11y += ", video"
            if isMuted { a11y += ", muted" }
            if item.duration > 0 {
                a11y += ", \(Self.formatDuration(item.duration))"
            }
        } else {
            a11y += ", photo"
        }
        if isUnavailable {
            switch unavailableReason {
            case .inICloud: a11y += ", in iCloud, double-tap to download"
            case .downloading: a11y += ", downloading"
            default: a11y += ", unavailable"
            }
        }
        if isLive && !isUnavailable { a11y += ", live" }
        if isLive && !isUnavailable && isLocked { a11y += ", locked" }
        accessibilityLabel = a11y
        isAccessibilityElement = true
    }

    /// Bottom-left overlay from `MediaTitleStore`, if the item has one.
    func applyOverlayTitle(forId id: String) {
        guard let title = MediaTitleStore.title(forId: id) else { return }
        captionLabel.text = title
        captionLabel.isHidden = false
        updateCaptionScrim()
    }

    /// True when the card is still showing the mountain / film placeholder.
    var isShowingPlaceholder: Bool { imageView.image == nil }

    /// Paints a late-arriving preview without resetting ⋯ / type-icon chrome.
    ///
    /// Framed the same way `configure` frames it: a still with a custom crop must not
    /// end up full-frame just because its thumbnail decoded after the first paint.
    func applyLoadedThumbnail(_ image: UIImage) {
        guard imageView.image == nil else { return }
        // A countdown tile borrows Show media as its backdrop; that art goes under
        // the digits at scrim strength, never as full-bright poster.
        if !countdownTimeLabel.isHidden {
            applyCountdownBackdrop(image)
            return
        }
        configuredSourceImage = image
        if let id = configuredMediaId {
            let framed = MediaFramingStore.framedStill(
                image, forId: id, fallback: imageView.contentMode
            )
            imageView.contentMode = framed.contentMode
            imageView.image = framed.image
        } else {
            imageView.image = image
        }
        if imageView.alpha == 0 { imageView.alpha = 1 }
        placeholderIcon.isHidden = true
        refreshTypeIconVisibility()
    }

    /// Soft “add” tile (New Show / Add media) — quiet fill, blue glyph.
    ///
    /// Pass an empty `title` for + -only tiles; VoiceOver still gets
    /// `accessibilityLabel` (defaults to `"Add"` when the caption is empty).
    /// - Parameter menu: When set, tap shows this pull-down (same pattern as header +).
    func configureActionTile(
        title: String,
        systemImage: String = "plus",
        menu: UIMenu? = nil,
        accessibilityLabel: String? = nil
    ) {
        resetChrome()
        cardView.backgroundColor = UIColor.tertiarySystemFill
        cardView.layer.borderWidth = 0
        let symbol = UIImage.SymbolConfiguration(pointSize: 28, weight: .medium)
        placeholderIcon.image = UIImage(systemName: systemImage, withConfiguration: symbol)
        placeholderIcon.tintColor = .accent
        placeholderIcon.isHidden = false
        // + alone is dead-center; titled tiles (New Show) keep the caption offset.
        placeholderCenterY.constant = title.isEmpty ? 0 : -10
        let voice = accessibilityLabel ?? (title.isEmpty ? "Add" : title)
        captionLabel.text = title
        captionLabel.textColor = .accent
        captionLabel.isHidden = title.isEmpty
        // Keep the title readable on the light fill without a dark scrim.
        captionScrimView.isHidden = true
        updateCaptionLayout()
        self.accessibilityLabel = voice
        isAccessibilityElement = true
        setPrimaryMenu(menu, accessibilityLabel: voice)
    }

    /// Hosts a system pull-down on the tile; clears when `menu` is nil.
    func setPrimaryMenu(_ menu: UIMenu?, accessibilityLabel: String? = nil) {
        menuButton.menu = menu
        menuButton.isHidden = menu == nil
        guard menu != nil else { return }
        isAccessibilityElement = false
        menuButton.isAccessibilityElement = true
        menuButton.accessibilityLabel = accessibilityLabel ?? self.accessibilityLabel
    }

    /// Configures a non-media home tile (Background, Camera, Show).
    /// - Parameter outlined: When true, draws a light stroke so a dark fill doesn't
    ///   disappear into the grid background.
    /// - Parameter thumbnailContentMode: `.scaleAspectFit` suits favicons; fill for snapshots.
    /// - Parameter titleNumberOfLines: Caption wrap; PDFs use 1 (tail ellipsis).
    /// - Parameter typeIcon: Top-leading content glyph. Tool tiles keep it
    ///   even without a poster.
    func configureSpecial(
        title: String,
        systemImage: String?,
        thumbnail: UIImage?,
        fillColor: UIColor,
        isLive: Bool,
        isLocked: Bool = false,
        outlined: Bool = false,
        thumbnailContentMode: UIView.ContentMode = .scaleAspectFill,
        titleNumberOfLines: Int = 2,
        typeIcon: ThumbnailTypeIcon? = nil
    ) {
        resetChrome()
        cardView.backgroundColor = fillColor
        imageView.contentMode = thumbnailContentMode
        imageView.image = thumbnail
        imageView.alpha = thumbnail == nil ? 0 : 1
        if let systemImage {
            placeholderIcon.image = UIImage(systemName: systemImage)
            placeholderIcon.tintColor = UIColor.white.withAlphaComponent(0.85)
            placeholderIcon.isHidden = thumbnail != nil
                || typeIcon?.hidesCenterPlaceholder == true
        } else {
            placeholderIcon.isHidden = true
        }
        captionLabel.text = title
        captionLabel.numberOfLines = titleNumberOfLines
        captionLabel.lineBreakMode = .byTruncatingTail
        captionLabel.isHidden = false
        setTypeIcon(typeIcon)
        updateCaptionScrim()
        setLive(isLive, isLocked: isLocked)
        if outlined {
            setIdleBorder(width: 1, color: .separator)
        }
        accessibilityLabel = isLive
            ? (isLocked ? "\(title), live, locked" : "\(title), live")
            : title
        if let typeIcon {
            let spoken = typeIcon.spokenName
            if title.compare(spoken, options: .caseInsensitive) != .orderedSame {
                accessibilityLabel = "\(accessibilityLabel ?? title), \(spoken)"
            }
        }
        isAccessibilityElement = true
    }

    func resetChrome() {
        removePTZPreview()
        contentView.alpha = 1
        imageView.image = nil
        imageView.alpha = 1.0
        imageView.contentMode = .scaleAspectFill
        placeholderIcon.isHidden = false
        placeholderCenterY.constant = -10
        countdownTimeLabel.isHidden = true
        countdownTimeLabel.text = nil
        countdownTimeLabel.textColor = .white
        captionLabel.isHidden = true
        captionLabel.text = nil
        captionLabel.textColor = .white
        captionLabel.textAlignment = .left
        captionLabel.numberOfLines = 2
        captionLabel.lineBreakMode = .byTruncatingTail
        captionScrimView.isHidden = true
        nameLabel.text = nil
        nameLabel.isHidden = true
        hideMediaBadges()
        selectionBadge.isHidden = true
        isLiveStroked = false
        idleBorderWidth = 0
        idleBorderColor = .clear
        cardView.layer.borderWidth = 0
        menuButton.menu = nil
        menuButton.isHidden = true
        menuButton.isAccessibilityElement = false
        clearMoreMenu()
        clearRewind()
        recycleCameraPreview()
        stopArrangeWiggle()
        configuredMediaId = nil
        configuredSourceImage = nil
    }

    /// Visible duration pill text, or nil when the overlay is hidden.
    var durationOverlayText: String? {
        guard !durationLabel.isHidden else { return nil }
        // A muted video's pill starts with the speaker glyph (an attachment character).
        let time = (durationLabel.text ?? "")
            .replacingOccurrences(of: "\u{FFFC}", with: "")
            .trimmingCharacters(in: .whitespaces)
        return time.isEmpty ? nil : time
    }

    /// Muted-speaker glyph, then the running time when there is one. Shares the
    /// duration pill so the caption keeps clear of it with no extra layout.
    static func mutedPillText(time: String?, font: UIFont) -> NSAttributedString {
        let config = UIImage.SymbolConfiguration(font: font)
        let glyph = UIImage(systemName: "speaker.slash.fill", withConfiguration: config)?
            .withTintColor(.white, renderingMode: .alwaysOriginal)
        let text = NSMutableAttributedString()
        if let glyph {
            text.append(NSAttributedString(attachment: NSTextAttachment(image: glyph)))
        }
        if let time {
            text.append(NSAttributedString(string: (glyph == nil ? "" : " ") + time))
        }
        return text
    }

    /// Clears duration / unavailable / type-icon chrome used only by media cells.
    func hideMediaBadges() {
        isMutedBadgeShown = false
        durationLabel.isHidden = true
        unavailableBadge.isHidden = true
        cameraRollMark?.isHidden = true
        setTypeIcon(nil)
    }

    /// Keeps the duration pill above thumbnail art and caption fade.
    func raiseDurationOverlay() {
        guard !durationLabel.isHidden else { return }
        cardView.bringSubviewToFront(durationLabel)
    }

    /// Multi-select state for the Add-to-Show picker (call after `configure…`).
    ///
    /// Shares the card border with `setLive`; picker cells are never live.
    func setPickerSelected(_ isSelected: Bool) {
        selectionBadge.image = UIImage(
            systemName: "checkmark.circle.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .bold)
        )
        selectionBadge.tintColor = .accent
        selectionBadge.backgroundColor = .white
        selectionBadge.isHidden = !isSelected
        setIdleBorder(width: isSelected ? 3 : 0, color: isSelected ? .accent : .clear)
    }

    /// - Parameter isLocked: When live is locked, the stroke uses amber.
    func setLive(_ isLive: Bool, isLocked: Bool = false) {
        isLiveStroked = isLive
        guard isLive else {
            cardView.layer.borderWidth = idleBorderWidth
            cardView.layer.borderColor = idleBorderColor.cgColor
            return
        }
        cardView.layer.borderWidth = 3
        cardView.layer.borderColor = (isLocked ? UIColor.systemOrange : .liveStroke).cgColor
    }

    /// Edge a tile keeps when it is *not* live (Camera's hairline, the outlined
    /// "Syncing…" placeholder).
    ///
    /// Registered here rather than written straight onto the layer so `setLive` stays
    /// the only owner of the card border. Stroke reconciliation re-asserts live state
    /// on tiles it did not configure, and it must be able to clear a stroke without
    /// also erasing chrome it knows nothing about.
    func setIdleBorder(width: CGFloat, color: UIColor) {
        idleBorderWidth = width
        idleBorderColor = color
        guard !isLiveStroked else { return }
        setLive(false)
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        hidesCaptions = false
        namesBelow = false
        resetChrome()
        setUpNext(false)
        setFrameOn(false)
        // The camera ribbon sets On / Off; a recycled tile must not keep saying it.
        accessibilityValue = nil
        cardView.backgroundColor = .secondarySystemBackground
    }

    /// Shows the ON badge for a camera frame that is on over the camera.
    func setFrameOn(_ on: Bool) {
        // Never build the badge just to hide it.
        guard on || frameOnBadgeIsLoaded else { return }
        frameOnBadgeIsLoaded = true
        frameOnBadge.isHidden = !on
        if on { cardView.bringSubviewToFront(frameOnBadge) }
    }

    // MARK: - Helpers

    private static func formatDuration(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// A label with internal padding, used for the duration and unavailable pills.
final class PaddedLabel: UILabel {
    private let insets = UIEdgeInsets(top: 3, left: 7, bottom: 3, right: 7)

    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: insets))
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: size.width + insets.left + insets.right,
                      height: size.height + insets.top + insets.bottom)
    }
}

/// Vertical `CAGradientLayer` host for caption readability scrims.
final class GradientView: UIView {
    /// Shade behind a white title at the bottom of a picture: clear, then dark enough
    /// where the words sit that they read on a white cover (a plain clear-to-dark ramp
    /// was only half strength at the title, about 2:1 on a white website thumbnail).
    /// Pair with three `locations`; the middle one is where the title's top edge sits.
    static let titleScrimColors: [UIColor] = [
        .clear,
        UIColor.black.withAlphaComponent(0.62),
        UIColor.black.withAlphaComponent(0.8)
    ]

    var colors: [UIColor] = [] {
        didSet { updateColors() }
    }
    var locations: [NSNumber] = [0, 1] {
        didSet { gradient.locations = locations }
    }

    private let gradient = CAGradientLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        // Clear→black must composite over the thumbnail; opaque skips that blend.
        isOpaque = false
        backgroundColor = .clear
        gradient.startPoint = CGPoint(x: 0.5, y: 0)
        gradient.endPoint = CGPoint(x: 0.5, y: 1)
        layer.addSublayer(gradient)
        updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradient.frame = bounds
    }

    private func updateColors() {
        gradient.colors = colors.map(\.cgColor)
        gradient.locations = locations
    }
}
