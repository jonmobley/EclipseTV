//
//  HeroScoreRowView.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//
//  Description: The row of large − score + controls under the preview while a
//               scoreboard card is on screen. Two teams share the width; more
//               scroll sideways.
//  Thread Safety: Main thread only - UIKit.
//

import UIKit

// MARK: - HeroScoreRowView

final class HeroScoreRowView: UIView {

    /// Height the row takes, including the gap above its cells.
    static let height: CGFloat = 88
    private static let topGap: CGFloat = 8
    private static let spacing: CGFloat = 8
    private static let minCellWidth: CGFloat = 148

    /// Called with a score's card field and +1 or −1.
    var onAdjust: ((_ key: String, _ delta: Int) -> Void)?

    private(set) var board: HeroScoreBoard?

    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private var cells: [HeroScoreCell] = []

    // MARK: - Initialization

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.delaysContentTouches = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        stack.spacing = Self.spacing
        stack.distribution = .fillEqually
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scrollView)
        scrollView.addSubview(stack)

        let content = scrollView.contentLayoutGuide
        let visible = scrollView.frameLayoutGuide
        // The cells stretch across the row when they all fit.
        let fill = stack.widthAnchor.constraint(equalTo: visible.widthAnchor)
        fill.priority = .defaultHigh
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor, constant: Self.topGap),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.heightAnchor.constraint(equalToConstant: Self.height - Self.topGap),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.heightAnchor.constraint(equalTo: visible.heightAnchor),
            fill
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Public Interface

    /// Shows `board`. Cells are kept when only the numbers changed, so a tap
    /// never moves the row's scroll position.
    func show(_ board: HeroScoreBoard) {
        let sameTeams = self.board?.cardId == board.cardId
            && self.board?.entries.map(\.key) == board.entries.map(\.key)
        self.board = board
        if !sameTeams { rebuild(count: board.entries.count) }
        for (cell, entry) in zip(cells, board.entries) {
            cell.apply(entry)
        }
    }

    // MARK: - Private

    private func rebuild(count: Int) {
        cells.forEach { $0.removeFromSuperview() }
        cells = (0..<count).map { _ in
            let cell = HeroScoreCell()
            cell.onAdjust = { [weak self] key, delta in self?.onAdjust?(key, delta) }
            stack.addArrangedSubview(cell)
            cell.widthAnchor.constraint(
                greaterThanOrEqualToConstant: Self.minCellWidth
            ).isActive = true
            return cell
        }
        scrollView.contentOffset = .zero
    }
}

// MARK: - HeroScoreCell

/// One team: its name over − score +.
private final class HeroScoreCell: UIView {

    var onAdjust: ((_ key: String, _ delta: Int) -> Void)?

    private var key = ""
    private let nameLabel = UILabel()
    private let scoreLabel = UILabel()
    private let minusButton = HeroScoreCell.button("minus")
    private let plusButton = HeroScoreCell.button("plus")

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .secondarySystemBackground
        layer.cornerRadius = 14
        layer.cornerCurve = .continuous

        nameLabel.font = .systemFont(ofSize: 13, weight: .medium)
        nameLabel.textColor = .secondaryLabel
        nameLabel.textAlignment = .center
        scoreLabel.font = .monospacedDigitSystemFont(ofSize: 26, weight: .semibold)
        scoreLabel.textColor = .label
        scoreLabel.textAlignment = .center
        scoreLabel.adjustsFontSizeToFitWidth = true

        minusButton.addAction(UIAction { [weak self] _ in self?.adjust(-1) }, for: .touchUpInside)
        plusButton.addAction(UIAction { [weak self] _ in self?.adjust(1) }, for: .touchUpInside)

        let controls = UIStackView(arrangedSubviews: [minusButton, scoreLabel, plusButton])
        controls.alignment = .center
        controls.spacing = 4
        let column = UIStackView(arrangedSubviews: [nameLabel, controls])
        column.axis = .vertical
        column.spacing = 4
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        NSLayoutConstraint.activate([
            column.centerYAnchor.constraint(equalTo: centerYAnchor),
            column.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            column.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func apply(_ entry: HeroScoreBoard.Entry) {
        key = entry.key
        nameLabel.text = entry.name
        scoreLabel.text = "\(entry.score)"
        scoreLabel.accessibilityLabel = "\(entry.name), \(entry.score)"
        minusButton.accessibilityLabel = "Take a point from \(entry.name)"
        plusButton.accessibilityLabel = "Add a point to \(entry.name)"
    }

    private func adjust(_ delta: Int) {
        Haptics.impactLight()
        onAdjust?(key, delta)
    }

    private static func button(_ symbol: String) -> UIButton {
        var config = UIButton.Configuration.gray()
        config.image = UIImage(
            systemName: symbol,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .bold)
        )
        config.cornerStyle = .capsule
        config.baseForegroundColor = .label
        let button = UIButton(configuration: config)
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 44),
            button.heightAnchor.constraint(equalToConstant: 44)
        ])
        return button
    }
}
