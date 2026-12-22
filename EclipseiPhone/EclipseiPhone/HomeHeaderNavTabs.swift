//
//  HomeHeaderNavTabs.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// Top-level header destinations on regular-width iPad.
enum HomeHeaderDestination: Int, CaseIterable {
    case home
    case show
    case library
    case music

    /// Tabs shown in the iPad header, in the iPhone's order (Home · Library ·
    /// Show); Music is the blue circle and its side panel instead.
    static let tabBarCases: [HomeHeaderDestination] = [.home, .library, .show]

    /// Visible tab title. Show may be replaced with the open album name.
    var title: String {
        switch self {
        case .home: return "Home"
        case .show: return "Show"
        case .library: return "Library"
        case .music: return "Music"
        }
    }

    /// Stable identifier for tests and accessibility.
    var accessibilityIdentifier: String {
        "home.nav.\(title.lowercased())"
    }
}

/// Whether the header uses visible tabs instead of the compact dropdown.
enum HomeHeaderNavLayout {

    /// Full iPad canvas only (regular width and height). Compact Split View
    /// and iPhone — including Plus landscape — keep the dropdown.
    static func showsDestinationTabs(
        horizontalSizeClass: UIUserInterfaceSizeClass,
        verticalSizeClass: UIUserInterfaceSizeClass
    ) -> Bool {
        horizontalSizeClass == .regular && verticalSizeClass == .regular
    }

    /// Home See All duplicates the iPad Show tab; compact still needs the link.
    static func showsHomeSeeAll(
        horizontalSizeClass: UIUserInterfaceSizeClass,
        verticalSizeClass: UIUserInterfaceSizeClass
    ) -> Bool {
        !showsDestinationTabs(
            horizontalSizeClass: horizontalSizeClass,
            verticalSizeClass: verticalSizeClass
        )
    }

    /// Library on iPad tabs is an instant swap; compact keeps the push slide.
    static func usesInstantLibraryTransition(
        horizontalSizeClass: UIUserInterfaceSizeClass,
        verticalSizeClass: UIUserInterfaceSizeClass
    ) -> Bool {
        showsDestinationTabs(
            horizontalSizeClass: horizontalSizeClass,
            verticalSizeClass: verticalSizeClass
        )
    }
}

/// Selected Home vs Show, plus whether Music is pinned beside the grid.
struct HomeHeaderNavSelection: Equatable {
    var isShowMode: Bool
    var isMusicPinned: Bool
    var showTitle: String
    /// The Media Library page is in front (its own copy of the tabs shows this).
    var isLibrary = false

    /// Home when no Show is open.
    static let home = HomeHeaderNavSelection(
        isShowMode: false,
        isMusicPinned: false,
        showTitle: HomeHeaderDestination.show.title
    )
}

/// Home · Library · Show as text tabs with a line under the current one, the
/// iPhone's tab look (`HomeTabStripView`, 2026-12-22; was a bordered cluster with
/// a grey pill). Music is the blue circle.
final class HomeHeaderNavTabs: UIView {

    /// Invoked when a destination tab is tapped.
    var onSelect: ((HomeHeaderDestination) -> Void)?

    private let stack = UIStackView()
    private var buttons: [HomeHeaderDestination: UIButton] = [:]
    private var selection = HomeHeaderNavSelection.home
    private let indicator = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
        apply(selection)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Updates selected tabs and the Show title.
    func apply(_ selection: HomeHeaderNavSelection) {
        self.selection = selection
        for destination in HomeHeaderDestination.tabBarCases {
            guard let button = buttons[destination] else { continue }
            style(button, destination: destination, selection: selection)
        }
        setNeedsLayout()
        guard window != nil, !UIAccessibility.isReduceMotionEnabled else { return }
        UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseInOut, .beginFromCurrentState]) {
            self.layoutIfNeeded()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        indicator.frame = indicatorFrame()
    }

    /// Under the current tab's words (not its wider tap target); none when no
    /// tab is current.
    private func indicatorFrame() -> CGRect {
        guard let current = HomeHeaderDestination.tabBarCases.first(where: {
            isSelected($0, selection: selection)
        }), let button = buttons[current] else { return .zero }
        stack.layoutIfNeeded()
        let words: CGRect
        if let label = button.titleLabel, label.bounds.width > 0 {
            words = label.convert(label.bounds, to: self)
        } else {
            words = stack.convert(button.frame, to: self)
        }
        // Same distance below the words as on the iPhone's tab row.
        return CGRect(x: words.minX, y: bounds.midY + 14, width: words.width, height: 2)
    }

    /// Testing only: the line sits under this tab.
    var underlinedDestination: HomeHeaderDestination? {
        HomeHeaderDestination.tabBarCases.first { isSelected($0, selection: selection) }
    }

    // MARK: - Setup

    private func setup() {
        backgroundColor = .clear
        stack.axis = .horizontal
        stack.alignment = .fill
        stack.distribution = .fill
        stack.spacing = 22
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        for destination in HomeHeaderDestination.tabBarCases {
            let button = makeTabButton(destination)
            buttons[destination] = button
            stack.addArrangedSubview(button)
        }

        indicator.backgroundColor = .label
        indicator.layer.cornerRadius = 1
        indicator.isUserInteractionEnabled = false
        addSubview(indicator)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(equalToConstant: 44)
        ])
    }

    private func makeTabButton(_ destination: HomeHeaderDestination) -> UIButton {
        let button = MinimumHitTargetButton(type: .system)
        button.accessibilityIdentifier = destination.accessibilityIdentifier
        button.addAction(UIAction { [weak self] _ in
            self?.onSelect?(destination)
        }, for: .touchUpInside)
        if destination == .show {
            button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        return button
    }

    private func style(
        _ button: UIButton,
        destination: HomeHeaderDestination,
        selection: HomeHeaderNavSelection
    ) {
        let selected = isSelected(destination, selection: selection)
        let title = destination == .show ? selection.showTitle : destination.title
        var config = UIButton.Configuration.plain()
        config.title = title
        config.baseForegroundColor = selected ? .label : .secondaryLabel
        config.contentInsets = .zero
        config.titleLineBreakMode = .byTruncatingTail
        // The iPhone tab row's type, one weight for every tab.
        config.titleTextAttributesTransformer =
            UIConfigurationTextAttributesTransformer { incoming in
                var outgoing = incoming
                outgoing.font = HomeTabStripView.tabFont
                return outgoing
            }
        button.configuration = config
        button.accessibilityLabel = destination.title
        button.accessibilityValue = selected ? "Selected" : nil
        button.accessibilityHint = hint(for: destination, selection: selection)
        button.accessibilityTraits = selected ? [.button, .selected] : .button
    }

    private func isSelected(
        _ destination: HomeHeaderDestination,
        selection: HomeHeaderNavSelection
    ) -> Bool {
        switch destination {
        case .home: return !selection.isShowMode && !selection.isLibrary
        case .show: return selection.isShowMode && !selection.isLibrary
        case .library: return selection.isLibrary
        case .music: return selection.isMusicPinned
        }
    }

    private func hint(
        for destination: HomeHeaderDestination,
        selection: HomeHeaderNavSelection
    ) -> String {
        switch destination {
        case .home:
            return "Returns to Home"
        case .show:
            if selection.isLibrary && selection.isShowMode { return "Returns to the Show" }
            return selection.isShowMode
                ? "Opens the Shows list"
                : "Opens a Show"
        case .library:
            return selection.isLibrary ? "" : "Opens the media Library"
        case .music:
            return "Shows Music"
        }
    }
}
