//
//  MusicSectionHeaderView.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// Section heading on the Music page ("Playlists", "Tracks"). The Tracks heading
/// carries the Sort button on its trailing edge; both sections use this view so the
/// two headings always line up.
final class MusicSectionHeaderView: UITableViewHeaderFooterView {

    static let reuseId = "musicSectionHeader"

    private let titleLabel = UILabel()
    /// Scroll-safe: a scroll that starts on the button must not pop its menu.
    let sortButton = ScrollSafeMenuButton(type: .system)

    override init(reuseIdentifier: String?) {
        super.init(reuseIdentifier: reuseIdentifier)

        // The system's own heading type and color, so this matches a plain titled header.
        let style = UIListContentConfiguration.header()
        titleLabel.font = style.textProperties.font
        titleLabel.textColor = style.textProperties.resolvedColor()
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        var config = UIButton.Configuration.plain()
        config.image = UIImage(systemName: "chevron.up.chevron.down")
        config.imagePlacement = .trailing
        config.imagePadding = 4
        config.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(
            pointSize: 11, weight: .semibold
        )
        config.baseForegroundColor = .secondaryLabel
        config.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 0)
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer {
            var attributes = $0
            attributes.font = .preferredFont(forTextStyle: .subheadline)
            return attributes
        }
        sortButton.configuration = config
        sortButton.accessibilityLabel = "Sort tracks"
        sortButton.translatesAutoresizingMaskIntoConstraints = false
        // The words are never squeezed: the heading has the whole row to give.
        sortButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        sortButton.setContentHuggingPriority(.required, for: .horizontal)

        contentView.addSubview(titleLabel)
        contentView.addSubview(sortButton)
        let margins = contentView.layoutMarginsGuide
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: margins.leadingAnchor),
            titleLabel.topAnchor.constraint(equalTo: margins.topAnchor),
            titleLabel.bottomAnchor.constraint(equalTo: margins.bottomAnchor),
            sortButton.leadingAnchor.constraint(
                greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 8
            ),
            sortButton.trailingAnchor.constraint(equalTo: margins.trailingAnchor),
            sortButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            // A full-height tap target; it may reach past the heading's own text line.
            sortButton.heightAnchor.constraint(equalToConstant: 44)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// - Parameter sort: The sort shown on the button, or nil for a heading without one.
    func configure(title: String, sort: MusicTrackSort?, menu: UIMenu?) {
        titleLabel.text = title
        sortButton.isHidden = sort == nil
        sortButton.menu = menu
        sortButton.configuration?.title = sort?.shortTitle
        sortButton.accessibilityValue = sort?.title
        // The button can be measured before it has words (its arrows alone are
        // about 28 pt wide) and keep that width, clipping the name on both sides.
        sortButton.invalidateIntrinsicContentSize()
        setNeedsLayout()
    }
}
