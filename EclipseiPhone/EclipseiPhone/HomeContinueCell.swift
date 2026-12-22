//
//  HomeContinueCell.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// Home's top card: pick up the last Show, or make the first one.
///
/// Replaces the marketing carousel (three static slides that did nothing when
/// tapped). Eclipse is mainly a standalone show player, so the most useful thing
/// at the top of Home is getting back into the Show you were running.
///
/// Uses the carousel's card size, so the Home layout and its tests are unchanged.
final class HomeContinueCell: UICollectionViewCell {

    static let reuseIdentifier = "HomeContinueCell"

    /// What the card offers.
    enum Content: Equatable {
        /// The most recently opened Show.
        case show(id: UUID, name: String, detail: String, cover: UIImage?)
        /// No Shows yet.
        case firstShow
    }

    /// Opens the Show, or creates the first one. Wired by the grid.
    var onPrimaryAction: (() -> Void)?

    private let card = UIView()
    private let coverView = UIImageView()
    /// The Show's own colours (same as its Recent tile) while it has no cover, so a new
    /// or empty Show is never a big blank panel.
    private let placeholderGradient = CAGradientLayer()
    private let placeholderIcon = UIImageView(
        image: UIImage(systemName: "rectangle.stack.fill")
    )
    private let scrim = CAGradientLayer()
    private let kickerLabel = UILabel()
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let actionButton = UIButton(type: .system)
    /// Text above the button (Get Started); Continue has no button.
    private let contentStack = UIStackView()
    private var textFullWidth: NSLayoutConstraint?
    private var cardWidth: NSLayoutConstraint?
    private var cardHeight: NSLayoutConstraint?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onPrimaryAction = nil
        coverView.image = nil
    }

    /// True while the card shows a Show on its colours, waiting for a cover.
    var isShowingPlaceholder: Bool {
        !placeholderGradient.isHidden && coverView.image == nil
    }

    /// Paints a cover that finished loading after the card was drawn.
    func applyLoadedCover(_ image: UIImage) {
        guard isShowingPlaceholder else { return }
        setCover(image, showId: nil)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = HomeHeroCarouselCell.cardSize(
            availableWidth: contentView.bounds.width,
            containerHeight: enclosingCollectionViewHeight,
            horizontalSizeClass: traitCollection.horizontalSizeClass
        )
        if cardWidth?.constant != size.width || cardHeight?.constant != size.height {
            cardWidth?.constant = size.width
            cardHeight?.constant = size.height
            contentView.layoutIfNeeded()
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        placeholderGradient.frame = card.bounds
        scrim.frame = card.bounds
        CATransaction.commit()
    }

    func configure(_ content: Content) {
        var button = actionButton.configuration ?? .filled()
        switch content {
        case let .show(id, name, detail, cover):
            kickerLabel.text = "CONTINUE"
            titleLabel.text = name
            detailLabel.text = detail
            setCover(cover, showId: id)
            // No button: the whole card opens the Show (owner found the big
            // white "Open" pill heavy, 2026-11-23), so the text gets the width.
            actionButton.isHidden = true
            accessibilityLabel = "Continue \(name)"
            accessibilityValue = detail
            accessibilityHint = "Opens this Show."
            setButtonBelowText(true)
        case .firstShow:
            kickerLabel.text = "GET STARTED"
            titleLabel.text = "Create your first Show"
            detailLabel.text = "Put photos, videos, websites and polls in order, then present them."
            setCover(nil, showId: nil)
            actionButton.isHidden = false
            button.title = "New Show"
            button.image = UIImage(systemName: "plus")
            accessibilityLabel = "Create your first Show"
            accessibilityValue = nil
            accessibilityHint = "Creates a new Show."
            // No cover to look at, so the text gets the full width and the button
            // sits under it; beside it the description was cut off mid-sentence.
            setButtonBelowText(true)
        }
        actionButton.configuration = button
    }

    // MARK: - Private

    /// A cover, else (for a Show) its colours and a Show icon, else plain dark grey.
    private func setCover(_ cover: UIImage?, showId: UUID?) {
        coverView.image = cover
        coverView.isHidden = cover == nil
        let showsPlaceholder = cover == nil && showId != nil
        if showsPlaceholder, let showId {
            placeholderGradient.colors = ShowCoverGradient.colors(for: showId).map(\.cgColor)
        }
        placeholderGradient.isHidden = !showsPlaceholder
        placeholderIcon.isHidden = !showsPlaceholder
    }

    private func setButtonBelowText(_ below: Bool) {
        contentStack.axis = below ? .vertical : .horizontal
        contentStack.alignment = below ? .leading : .bottom
        contentStack.spacing = below ? 14 : 12
        detailLabel.numberOfLines = below ? 3 : 2
        textFullWidth?.isActive = below
    }

    private func setUp() {
        card.backgroundColor = UIColor(white: 0.12, alpha: 1)
        card.layer.applyContinuousCorner(radius: CornerRadii.large)
        card.clipsToBounds = true
        card.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(card)

        placeholderGradient.isHidden = true
        card.layer.addSublayer(placeholderGradient)

        placeholderIcon.tintColor = UIColor.white.withAlphaComponent(0.55)
        placeholderIcon.contentMode = .scaleAspectFit
        placeholderIcon.isHidden = true
        placeholderIcon.isAccessibilityElement = false
        placeholderIcon.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(placeholderIcon)

        coverView.contentMode = .scaleAspectFill
        coverView.clipsToBounds = true
        coverView.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(coverView)

        // Keeps white text readable over any cover.
        scrim.colors = GradientView.titleScrimColors.map(\.cgColor)
        scrim.locations = [0.3, 0.68, 1]
        card.layer.addSublayer(scrim)

        kickerLabel.font = .scaled(12, weight: .semibold, relativeTo: .caption1, maximumPointSize: 18)
        kickerLabel.textColor = UIColor.white.withAlphaComponent(0.7)
        titleLabel.font = .scaled(26, weight: .bold, relativeTo: .title2, maximumPointSize: 34)
        titleLabel.textColor = .white
        titleLabel.numberOfLines = 2
        detailLabel.font = .scaled(14, weight: .medium, relativeTo: .subheadline, maximumPointSize: 20)
        detailLabel.textColor = UIColor.white.withAlphaComponent(0.8)
        detailLabel.numberOfLines = 2
        for label in [kickerLabel, titleLabel, detailLabel] {
            label.adjustsFontForContentSizeCategory = true
        }

        var config = UIButton.Configuration.filled()
        config.cornerStyle = .capsule
        config.baseBackgroundColor = .white
        config.baseForegroundColor = .black
        config.imagePadding = 6
        config.preferredSymbolConfigurationForImage =
            UIImage.SymbolConfiguration(pointSize: 12, weight: .bold)
        actionButton.configuration = config
        actionButton.setContentHuggingPriority(.required, for: .horizontal)
        actionButton.addAction(UIAction { [weak self] _ in
            self?.onPrimaryAction?()
        }, for: .touchUpInside)

        let text = UIStackView(arrangedSubviews: [kickerLabel, titleLabel, detailLabel])
        text.axis = .vertical
        text.spacing = 4
        let bottom = contentStack
        bottom.addArrangedSubview(text)
        bottom.addArrangedSubview(actionButton)
        textFullWidth = text.widthAnchor.constraint(equalTo: bottom.widthAnchor)
        setButtonBelowText(false)
        bottom.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(bottom)

        let width = card.widthAnchor.constraint(equalToConstant: 320)
        let height = card.heightAnchor.constraint(equalToConstant: 180)
        cardWidth = width
        cardHeight = height
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor),
            card.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            width,
            height,
            coverView.topAnchor.constraint(equalTo: card.topAnchor),
            coverView.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            coverView.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            coverView.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            bottom.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18),
            bottom.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -18),
            bottom.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16),
            bottom.topAnchor.constraint(greaterThanOrEqualTo: card.topAnchor, constant: 12),
            // Centred a little above the middle, clear of the words at the bottom.
            placeholderIcon.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            placeholderIcon.centerYAnchor.constraint(equalTo: card.centerYAnchor, constant: -24),
            placeholderIcon.heightAnchor.constraint(equalTo: card.heightAnchor, multiplier: 0.22),
            placeholderIcon.widthAnchor.constraint(equalTo: placeholderIcon.heightAnchor, multiplier: 1.2)
        ])

        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    private var enclosingCollectionViewHeight: CGFloat {
        var view: UIView? = superview
        while let current = view {
            if let collection = current as? UICollectionView {
                return collection.bounds.height
            }
            view = current.superview
        }
        return 0
    }

    // The whole card is the button, for VoiceOver and for taps.
    override func accessibilityActivate() -> Bool {
        onPrimaryAction?()
        return true
    }
}
