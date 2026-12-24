//
//  LibraryGridViewController+LiveFilter.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Live Button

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

    /// Two or more live cards, or one that is out of sight.
    static func offersButton(liveCount: Int, loneLiveCardIsHidden: Bool) -> Bool {
        liveCount >= 2 || (liveCount == 1 && loneLiveCardIsHidden)
    }
}

extension LibraryGridViewController {

    /// Room the grid leaves for the button while filtering.
    static let liveFilterBarHeight: CGFloat = 44

    var isFilteringLive: Bool { liveFilter != nil }

    /// Surface ids of the cards drawn as live, in grid order.
    private func liveSurfaceIds(among surface: [String]) -> [String] {
        surface.filter { id in
            guard let item = showGridItem(forSurfaceId: id) else { return false }
            return carriesLiveStroke(item)
        }
    }

    /// Brings the filter and the button up to date with what is live.
    func syncLiveFilter() {
        guard isShowMode, !isArranging, !isSelecting, !isSearchingShow else {
            liveCardIds = []
            liveFilter = nil
            refreshLiveFilterButton()
            return
        }
        let surface = openShowSurfaceIds
        liveCardIds = liveSurfaceIds(among: surface)
        if let filter = liveFilter {
            let next = filter.updated(liveIds: liveCardIds, allIds: surface)
            if next != filter {
                liveFilter = next
                reloadForLiveFilterChange()
                return
            }
        }
        // Found here, once: scrolling asks every frame and the grid's list is
        // too costly to rebuild that often.
        loneLiveCardIndex = liveCardIds.count == 1
            ? Self.indexOfShowMember(liveCardIds[0], in: openShowGridItems)
            : nil
        refreshLiveFilterButton()
    }

    /// Ends the filter without reloading, for callers that reload anyway.
    func endLiveFilter() {
        guard isFilteringLive else { return }
        liveFilter = nil
        syncHeroOverlayInsets(preservingProgress: currentHeroScrollProgress())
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
        refreshLiveFilterButton()
        UIAccessibility.post(notification: .layoutChanged, argument: liveFilterButton)
    }

    private func reloadForLiveFilterChange() {
        syncHeroOverlayInsets(preservingProgress: currentHeroScrollProgress())
        showCollectionView.reloadData()
        showCollectionView.layoutIfNeeded()
        syncVisibleShowTileLiveStrokes()
    }

    /// True when the one live card is mostly scrolled out of the grid.
    private var isLoneLiveCardHidden: Bool {
        guard liveCardIds.count == 1,
              let index = loneLiveCardIndex,
              let section = sectionIndex(for: .shows),
              let frame = showCollectionView.layoutAttributesForItem(
                  at: IndexPath(item: index, section: section)
              )?.frame else { return false }
        let grid = showCollectionView
        let top = grid.contentOffset.y + grid.adjustedContentInset.top
        let bottom = grid.contentOffset.y + grid.bounds.height - grid.adjustedContentInset.bottom
        guard bottom > top else { return false }
        return frame.midY < top || frame.midY > bottom
    }

    /// Shows, titles and places the button.
    func refreshLiveFilterButton() {
        let count = liveCardIds.count
        let filtering = isFilteringLive
        let shows = filtering || LiveCardFilter.offersButton(
            liveCount: count, loneLiveCardIsHidden: isLoneLiveCardHidden
        )
        liveFilterButton.isHidden = !shows
        guard shows else { return }

        var config = liveFilterButton.configuration
        config?.title = "\(count) Live"
        config?.image = UIImage(systemName: filtering ? "xmark" : "circle.fill")
        config?.baseBackgroundColor = filtering ? .liveStroke : .secondarySystemBackground
        config?.baseForegroundColor = filtering ? .white : .liveStroke
        if config != liveFilterButton.configuration {
            liveFilterButton.configuration = config
        }
        liveFilterButton.accessibilityLabel = filtering
            ? "Show all cards"
            : "Show only live cards, \(count) live"

        // Same spot filtering or not: just under the preview's chrome.
        let reserved = filtering ? Self.liveFilterBarHeight : 0
        let top = showCollectionView.contentInset.top - reserved + 4
        if liveFilterTopConstraint?.constant != top {
            liveFilterTopConstraint?.constant = top
        }
        view.bringSubviewToFront(liveFilterButton)
    }

    func installLiveFilterButton() {
        view.addSubview(liveFilterButton)
        let top = liveFilterButton.topAnchor.constraint(equalTo: gridHost.topAnchor)
        liveFilterTopConstraint = top
        NSLayoutConstraint.activate([
            top,
            liveFilterButton.centerXAnchor.constraint(equalTo: gridHost.centerXAnchor)
        ])
    }

    static func makeLiveFilterButton() -> UIButton {
        var config = UIButton.Configuration.filled()
        config.cornerStyle = .capsule
        config.imagePadding = 6
        config.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(
            pointSize: 9, weight: .bold
        )
        config.contentInsets = NSDirectionalEdgeInsets(
            top: 8, leading: 14, bottom: 8, trailing: 14
        )
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer {
            var attributes = $0
            attributes.font = UIFontMetrics(forTextStyle: .subheadline)
                .scaledFont(for: .systemFont(ofSize: 15, weight: .semibold))
            return attributes
        }
        let button = UIButton(configuration: config)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.isHidden = true
        button.accessibilityIdentifier = "liveFilterButton"
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOpacity = 0.35
        button.layer.shadowRadius = 6
        button.layer.shadowOffset = CGSize(width: 0, height: 2)
        return button
    }

    // MARK: - Scrolling

    /// A lone live card scrolling out of sight brings the button up.
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView === showCollectionView, liveCardIds.count == 1,
              !isFilteringLive else { return }
        refreshLiveFilterButton()
    }
}
