//
//  AddDrawerViewController.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// The slide-up drawer behind the header "+" and the Show's "+" card: every add
/// choice as a tile, grouped. Choosing one closes the drawer, then runs it.
final class AddDrawerViewController: UIViewController {

    struct Group {
        let title: String
        let actions: [UIAction]
    }

    private static let columns = 4
    private static let spacing: CGFloat = 8
    private static let margin: CGFloat = 16

    let groups: [Group]
    private let scrollView = UIScrollView()
    private let content = UIStackView()

    init(groups: [Group]) {
        self.groups = groups.filter { !$0.actions.isEmpty }
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .formSheet
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .secondarySystemBackground

        content.axis = .vertical
        content.spacing = Self.spacing
        for group in groups {
            let header = makeHeader(group.title)
            content.addArrangedSubview(header)
            var last: UIView = header
            for start in stride(from: 0, to: group.actions.count, by: Self.columns) {
                let row = makeRow(Array(group.actions.dropFirst(start).prefix(Self.columns)))
                content.addArrangedSubview(row)
                last = row
            }
            content.setCustomSpacing(Self.margin, after: last)
        }

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        content.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        scrollView.addSubview(content)
        let frame = scrollView.frameLayoutGuide
        let inner = scrollView.contentLayoutGuide
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            content.topAnchor.constraint(equalTo: inner.topAnchor, constant: 24),
            content.bottomAnchor.constraint(equalTo: inner.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: frame.leadingAnchor, constant: Self.margin),
            content.trailingAnchor.constraint(equalTo: frame.trailingAnchor, constant: -Self.margin)
        ])
        configureSheet()
    }

    /// As tall as its tiles, so all choices show at once; draggable to full height.
    private func configureSheet() {
        guard let sheet = sheetPresentationController else { return }
        let fitted = UISheetPresentationController.Detent.custom(
            identifier: .init("addChoices")
        ) { [weak self] context in
            guard let self else { return context.maximumDetentValue }
            let width = (self.view.bounds.width > 0 ? self.view.bounds.width : 375)
                - Self.margin * 2
            let height = self.content.systemLayoutSizeFitting(
                CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
                withHorizontalFittingPriority: .required,
                verticalFittingPriority: .fittingSizeLevel
            ).height + 24
            return min(height, context.maximumDetentValue)
        }
        sheet.detents = [fitted, .large()]
        sheet.prefersGrabberVisible = true
    }

    private func makeHeader(_ title: String) -> UILabel {
        let label = UILabel()
        label.text = title
        label.font = .preferredFont(forTextStyle: .footnote)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .secondaryLabel
        label.accessibilityTraits = .header
        return label
    }

    private func makeRow(_ actions: [UIAction]) -> UIStackView {
        var views: [UIView] = actions.map(makeTile)
        // Keeps a short row's tiles the same width as a full row's.
        while views.count < Self.columns { views.append(UIView()) }
        let row = UIStackView(arrangedSubviews: views)
        row.distribution = .fillEqually
        row.spacing = Self.spacing
        return row
    }

    private func makeTile(_ action: UIAction) -> UIButton {
        var config = UIButton.Configuration.gray()
        config.title = action.title
        config.image = action.image
        config.imagePlacement = .top
        config.imagePadding = 8
        config.titleAlignment = .center
        config.baseForegroundColor = .label
        config.imageColorTransformer = UIConfigurationColorTransformer { _ in .accent }
        config.preferredSymbolConfigurationForImage =
            UIImage.SymbolConfiguration(pointSize: 22, weight: .medium)
        config.background.cornerRadius = 14
        config.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 4, bottom: 10, trailing: 4)
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer {
            var attributes = $0
            attributes.font = .preferredFont(forTextStyle: .caption1)
            return attributes
        }
        let button = UIButton(configuration: config)
        button.isEnabled = !action.attributes.contains(.disabled)
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 84).isActive = true
        button.addAction(UIAction { [weak self] _ in self?.choose(action) }, for: .primaryActionTriggered)
        return button
    }

    /// Closes first: most choices present a screen of their own.
    private func choose(_ action: UIAction) {
        dismiss(animated: true) {
            UIButton().sendAction(action)
        }
    }
}
