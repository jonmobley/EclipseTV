//
//  LibraryGridViewController+LiveControls.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// The iPhone's row of Screenshot, Lock, Freeze and Blackout: under the header,
/// above the preview, upright and sideways.
extension LibraryGridViewController {

    private static let liveControlsRowHeight: CGFloat = 44
    /// Above the preview: a 2 pt lead, the row, then 6 pt.
    private static let liveControlsBlock = liveControlsRowHeight + 8

    /// How far the row pushes the preview below its usual top margin.
    var liveControlsExtent: CGFloat {
        guard liveControlsRow != nil, isShowMode, showsLiveHero else { return 0 }
        return Self.liveControlsBlock - headerInset
    }

    /// Places the row once, then keeps it and the preview's top in step with
    /// the page. Which buttons show is the header's business.
    func syncLiveControlsRow() {
        guard let row = liveControlsRow else { return }
        if row.superview !== view {
            view.addSubview(row)
            let safe = view.safeAreaLayoutGuide
            // Centred on the preview, pushed inwards if that would leave the page.
            let centre = row.centerXAnchor.constraint(equalTo: liveHeader.centerXAnchor)
            centre.priority = .defaultHigh - 1
            NSLayoutConstraint.activate([
                row.topAnchor.constraint(
                    equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 2
                ),
                centre,
                row.leadingAnchor.constraint(greaterThanOrEqualTo: safe.leadingAnchor),
                row.trailingAnchor.constraint(lessThanOrEqualTo: safe.trailingAnchor),
                row.heightAnchor.constraint(equalToConstant: Self.liveControlsRowHeight)
            ])
        }
        row.isHidden = !(isShowMode && showsLiveHero)
        // Beside the cards (sideways) the row stays within the preview's column.
        row.limitWidth(to: isSideBySideChrome ? liveHeader : nil)
        row.setNeedsLayout()
        let top = headerInset + liveControlsExtent
        heroTopConstraint?.constant = top
        sideBySideHeroTopConstraint?.constant = top
        view.bringSubviewToFront(row)
    }
}

/// The words-and-icons row. As wide as its buttons when they fit; otherwise
/// (large text, a narrow phone or column) it swipes sideways.
final class LiveControlsRowView: UIScrollView {

    /// The gap between buttons in the sideways column.
    private static let columnSpacing: ClosedRange<CGFloat> = 2...12

    private let stack: UIStackView
    private var columnWidth: NSLayoutConstraint?
    /// Asks the owner of the buttons for smaller ones (in a column), or not.
    var onCompactChange: ((Bool) -> Void)?

    init(buttons: [UIButton]) {
        stack = UIStackView(arrangedSubviews: buttons)
        super.init(frame: .zero)
        stack.alignment = .center
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        translatesAutoresizingMaskIntoConstraints = false
        showsHorizontalScrollIndicator = false
        scrollsToTop = false
        addSubview(stack)
        let natural = frameLayoutGuide.widthAnchor.constraint(equalTo: stack.widthAnchor)
        natural.priority = .defaultHigh
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: contentLayoutGuide.trailingAnchor),
            stack.topAnchor.constraint(equalTo: contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: contentLayoutGuide.bottomAnchor),
            stack.heightAnchor.constraint(equalTo: frameLayoutGuide.heightAnchor),
            natural
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// A swipe that starts on a button scrolls the row rather than pressing it.
    override func touchesShouldCancel(in view: UIView) -> Bool { true }

    func limitWidth(to column: UIView?) {
        guard columnWidth?.secondItem !== column else { return }
        columnWidth?.isActive = false
        columnWidth = column.map { widthAnchor.constraint(lessThanOrEqualTo: $0.widthAnchor) }
        columnWidth?.isActive = true
        stack.spacing = column == nil ? 4 : Self.columnSpacing.lowerBound
        onCompactChange?(column != nil)
        setNeedsLayout()
    }

    override func layoutSubviews() {
        spreadInColumn()
        super.layoutSubviews()
    }

    /// Sideways, shares the column's spare width out between the buttons, so a
    /// wide preview gives them air and a narrow one still fits them all.
    private func spreadInColumn() {
        guard let column = columnWidth?.secondItem as? UIView, column.bounds.width > 0 else { return }
        let shown = stack.arrangedSubviews.filter { !$0.isHidden }
        guard shown.count > 1 else { return }
        let buttons = shown.reduce(0) {
            $0 + $1.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).width
        }
        let spare = (column.bounds.width - buttons) / CGFloat(shown.count - 1)
        let spacing = min(Self.columnSpacing.upperBound,
                          max(Self.columnSpacing.lowerBound, spare.rounded(.down)))
        if stack.spacing != spacing { stack.spacing = spacing }
    }
}
