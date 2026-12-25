//
//  LibraryGridViewController+LiveFilter.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Live Row

/// When the "N Live" button shows, and which cards the filtered grid holds.
struct LiveCardFilter: Equatable {
    /// Cards the filtered grid holds: live when filtering began, or since.
    /// A card turned off stays, so nothing moves under a finger.
    private(set) var cardIds: Set<String>
    /// Every card the Show had then, to notice one being added.
    private let knownIds: Set<String>

    init(liveIds: [String], allIds: [String]) {
        cardIds = Set(liveIds)
        knownIds = Set(allIds)
    }

    /// The filter after the Show changed, or nil when it should end: a card was
    /// added (it must be seen), or none of the filtered cards is left.
    func updated(liveIds: [String], allIds: [String]) -> LiveCardFilter? {
        guard Set(allIds).isSubset(of: knownIds),
              allIds.contains(where: { cardIds.contains($0) }) else { return nil }
        var next = self
        next.cardIds.formUnion(liveIds)
        return next
    }

    /// Two or more live cards. Not for a lone card scrolled out of view: the
    /// row would open mid-scroll and move the cards under the finger.
    static func offersButton(liveCount: Int) -> Bool {
        liveCount >= 2
    }
}

/// The row just above the cards, drawn like the Mac's card tabs: "All" and
/// "N Live", names only, on a soft fill while chosen.
final class HeroLiveRowView: UIView {

    private static let tabHeight: CGFloat = 32
    /// Black space from the chrome above to the tabs, and from the tabs to the cards.
    static let gap: CGFloat = 12

    static func height(topGap: CGFloat) -> CGFloat {
        topGap + tabHeight + gap
    }

    /// Less than `gap` when what is above already ends in padding of its own.
    var topGap = HeroLiveRowView.gap {
        didSet { tabsTop?.constant = topGap }
    }
    private var tabsTop: NSLayoutConstraint?

    /// Shows every card again.
    let allButton = HeroLiveRowView.makeTab(identifier: "liveFilterAllButton")
    /// Shows only the live cards.
    let button = HeroLiveRowView.makeTab(identifier: "liveFilterButton")

    /// Leading, like the Mac's; centred when the phone is sideways, where the
    /// round Camera button sits over the leading corner.
    var centersTabs = false {
        didSet {
            guard centersTabs != oldValue else { return }
            leadingTabs?.isActive = !centersTabs
            centeredTabs?.isActive = centersTabs
        }
    }
    private var leadingTabs: NSLayoutConstraint?
    private var centeredTabs: NSLayoutConstraint?

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        clipsToBounds = true

        let tabs = UIStackView(arrangedSubviews: [allButton, button])
        tabs.translatesAutoresizingMaskIntoConstraints = false
        tabs.spacing = 4
        addSubview(tabs)
        let leading = tabs.leadingAnchor.constraint(equalTo: leadingAnchor)
        leadingTabs = leading
        centeredTabs = tabs.centerXAnchor.constraint(equalTo: centerXAnchor)
        let top = tabs.topAnchor.constraint(equalTo: topAnchor, constant: topGap)
        // Gives way while the row slides shut.
        top.priority = .defaultHigh
        tabsTop = top
        NSLayoutConstraint.activate([
            leading,
            top,
            tabs.heightAnchor.constraint(equalToConstant: Self.tabHeight)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Titles both tabs. The live one is blue, as a live tab is on the Mac.
    func show(liveCount: Int, filtering: Bool) {
        Self.style(allButton, title: "All", chosen: !filtering, color: .label)
        Self.style(button, title: "\(liveCount) Live", chosen: filtering, color: .liveStroke)
        allButton.accessibilityLabel = "All cards"
        button.accessibilityLabel = "Live cards only, \(liveCount) live"
    }

    private static func style(_ button: UIButton, title: String, chosen: Bool, color: UIColor) {
        var config = button.configuration
        config?.title = title
        config?.baseForegroundColor = chosen || color != .label ? color : .secondaryLabel
        config?.background.backgroundColor = chosen
            ? UIColor.label.withAlphaComponent(0.14)
            : .clear
        if config != button.configuration {
            button.configuration = config
        }
        button.largeContentTitle = title
        button.accessibilityTraits = chosen ? [.button, .selected] : .button
    }

    private static func makeTab(identifier: String) -> UIButton {
        var config = UIButton.Configuration.plain()
        config.cornerStyle = .fixed
        config.background.cornerRadius = 8
        config.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 14, bottom: 4, trailing: 14)
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer {
            var attributes = $0
            attributes.font = .systemFont(ofSize: 15, weight: .semibold)
            return attributes
        }
        let button = UIButton(configuration: config)
        button.accessibilityIdentifier = identifier
        button.showsLargeContentViewer = true
        button.addInteraction(UILargeContentViewerInteraction())
        return button
    }
}

extension LibraryGridViewController {

    var isFilteringLive: Bool { liveFilter != nil }

    /// Surface ids of the cards drawn as live, in grid order.
    private func liveSurfaceIds(among surface: [String]) -> [String] {
        surface.filter { id in
            guard let item = showGridItem(forSurfaceId: id) else { return false }
            return carriesLiveStroke(item)
        }
    }

    /// Brings the filter and the row up to date with what is live.
    func syncLiveFilter() {
        guard isShowMode, !isArranging, !isSelecting, !isSearchingShow else {
            liveCardIds = []
            liveFilter = nil
            syncLiveRow()
            return
        }
        let surface = openShowSurfaceIds
        liveCardIds = liveSurfaceIds(among: surface)
        if let filter = liveFilter {
            let next = filter.updated(liveIds: liveCardIds, allIds: surface)
            if next != filter {
                liveFilter = next
                reloadForLiveFilterChange()
            }
        }
        syncLiveRow()
    }

    /// Ends the filter without reloading, for callers that reload anyway.
    func endLiveFilter() {
        guard isFilteringLive else { return }
        liveFilter = nil
        syncLiveRow()
    }

    @objc func showAllCards() {
        if isFilteringLive { toggleLiveFilter() }
    }

    @objc func toggleLiveFilter() {
        if isFilteringLive {
            liveFilter = nil
        } else {
            let surface = openShowSurfaceIds
            let live = liveSurfaceIds(among: surface)
            guard !live.isEmpty else { return }
            liveFilter = LiveCardFilter(liveIds: live, allIds: surface)
        }
        Haptics.impactLight()
        reloadForLiveFilterChange()
        showCollectionView.setContentOffset(
            CGPoint(x: 0, y: -showCollectionView.adjustedContentInset.top), animated: false
        )
        syncLiveRow()
        UIAccessibility.post(notification: .layoutChanged, argument: heroLiveRow.button)
    }

    private func reloadForLiveFilterChange() {
        showCollectionView.reloadData()
        showCollectionView.layoutIfNeeded()
        syncVisibleShowTileLiveStrokes()
    }

    /// Height the row takes right now.
    var heroLiveRowHeight: CGFloat {
        showsLiveHero && presentedHeroLiveRow
            ? HeroLiveRowView.height(topGap: heroLiveRowTopGap) : 0
    }

    /// A docked ribbon ends in padding of its own, which counts toward the gap.
    private var heroLiveRowTopGap: CGFloat {
        docksLiveSlideshowRibbon && !showsLiveNote
            ? HeroLiveRowView.gap - Self.slideshowRibbonBottomPadding
            : HeroLiveRowView.gap
    }

    /// Titles the button and decides whether the row is wanted. Every chrome
    /// pass starts here.
    func refreshHeroLiveRow() {
        let count = liveCardIds.count
        let filtering = isFilteringLive
        presentedHeroLiveRow = isShowMode && !isArranging && !isSelecting && !isSearchingShow
            && (filtering || LiveCardFilter.offersButton(liveCount: count))
        // A row on its way out keeps its last title while it slides shut.
        guard presentedHeroLiveRow else { return }

        heroLiveRow.show(liveCount: count, filtering: filtering)
    }

    /// The live cards or the rules changed. The title updates at once; the
    /// chrome only moves when the row appears or leaves, easing like the ribbon.
    func syncLiveRow() {
        guard isViewLoaded else { return }
        let wasShowing = presentedHeroLiveRow
        refreshHeroLiveRow()
        if wasShowing != presentedHeroLiveRow { applyHeroChrome() }
    }

    /// Opens or parks the row. Runs in every chrome pass.
    func layoutHeroLiveRow() {
        let height = heroLiveRowHeight
        heroLiveRow.centersTabs = isSideBySideChrome
        heroLiveRow.topGap = heroLiveRowTopGap
        heroLiveRowHeightConstraint?.constant = height
        heroLiveRow.alpha = height > 0 ? 1 : 0
        heroLiveRow.isUserInteractionEnabled = height > 0
        if height > 0 {
            view.bringSubviewToFront(heroLiveRow)
        }
    }
}
