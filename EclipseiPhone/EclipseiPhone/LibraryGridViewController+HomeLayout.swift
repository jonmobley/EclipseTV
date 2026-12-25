//
//  LibraryGridViewController+HomeLayout.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Home Compositional Layout

extension LibraryGridViewController {

    enum HomeSection: Hashable {
        case hero
        case tools
        case slideshowRibbon
        case shows
    }

    /// Section order for one page. Home and Show are separate collection views,
    /// so these lists never share a cell.
    ///
    /// Home: hero carousel, then Recent. A Show uses one media grid
    /// (tools + members from `surfaceIds`); no fixed tools band.
    /// Live ribbon docks under the hero chrome, so pass
    /// `showsSlideshowRibbon: false` for the scrolling Show grid.
    /// `hidesHero` drops the carousel (iPhone landscape) so Recent starts at the top.
    static func visibleHomeSections(
        isShowMode: Bool,
        showsSlideshowRibbon: Bool,
        hidesHero: Bool = false
    ) -> [HomeSection] {
        guard isShowMode else { return hidesHero ? [.shows] : [.hero, .shows] }
        var sections: [HomeSection] = []
        if showsSlideshowRibbon {
            sections.append(.slideshowRibbon)
        }
        sections.append(.shows)
        return sections
    }

    /// Live ribbon stays docked under the hero so Show thumbs can scroll alone.
    static func showsInGridSlideshowRibbon(
        liveRibbon: Bool,
        sideBySideChrome: Bool
    ) -> Bool {
        _ = liveRibbon
        _ = sideBySideChrome
        return false
    }

    /// Home / Show layout inputs, re-read on every layout pass.
    struct HomeLayoutState {
        var isShowMode: Bool
        var showsSlideshowRibbon: Bool
        /// iPhone landscape: no marketing carousel on Home.
        var hidesHero: Bool = false
        /// Display Mode whose tile shape the live ribbon uses
        /// (see `ribbonThumbOrientation`).
        var ribbonOrientation: ExternalOutputOrientation = ExternalOutputSettings.orientation

        /// Home with nothing playing — the state to assume once the controller is gone.
        static let home = HomeLayoutState(
            isShowMode: false,
            showsSlideshowRibbon: false
        )

        var sections: [HomeSection] {
            LibraryGridViewController.visibleHomeSections(
                isShowMode: isShowMode,
                showsSlideshowRibbon: showsSlideshowRibbon,
                hidesHero: hidesHero
            )
        }
    }

    /// Tools row (3-up) + optional live slideshow ribbon + Recent/Show grid.
    ///
    /// `state` is sampled per pass rather than captured once. The data source derives
    /// its section count from the same mutable state (open Show, live slideshow) on
    /// every query, so a layout holding a snapshot of it can be asked for a section
    /// it doesn't know — which UIKit treats as a fatal client error, not a glitch.
    static func makeHomeLayout(
        sectionInset: CGFloat,
        spacing: CGFloat,
        state: @escaping () -> HomeLayoutState
    ) -> UICollectionViewCompositionalLayout {
        HomeGridLayout { sectionIndex, environment in
            let width = environment.container.effectiveContentSize.width
            let live = state()
            let visible = live.sections
            guard visible.indices.contains(sectionIndex) else {
                return Self.unknownSection()
            }
            switch visible[sectionIndex] {
            case .hero:
                return Self.heroSection(
                    containerWidth: width,
                    containerHeight: environment.container.effectiveContentSize.height,
                    sectionInset: sectionInset,
                    horizontalSizeClass: environment.traitCollection.horizontalSizeClass
                )
            case .tools:
                return Self.toolsSection(
                    containerWidth: width,
                    sectionInset: sectionInset,
                    spacing: spacing
                )
            case .slideshowRibbon:
                return Self.slideshowRibbonSection(
                    containerWidth: width,
                    sectionInset: sectionInset,
                    spacing: spacing,
                    orientation: live.ribbonOrientation
                )
            case .shows:
                if live.isShowMode {
                    return Self.showMediaSection(
                        containerWidth: width,
                        sectionInset: sectionInset,
                        spacing: spacing
                    )
                }
                return Self.showsGridSection(
                    containerWidth: width,
                    containerHeight: environment.container.effectiveContentSize.height,
                    sectionInset: sectionInset,
                    spacing: spacing
                )
            }
        }
    }

    /// Height of the Home hero carousel (16:9 card + page dots).
    static func heroBandHeight(
        containerWidth: CGFloat,
        containerHeight: CGFloat,
        sectionInset: CGFloat,
        horizontalSizeClass: UIUserInterfaceSizeClass
    ) -> CGFloat {
        HomeHeroCarouselCell.bandHeight(
            availableWidth: containerWidth - sectionInset * 2,
            containerHeight: containerHeight,
            horizontalSizeClass: horizontalSizeClass
        )
    }

    /// Marketing carousel above Recent. Full-bleed 16:9 on a tall phone; a shorter
    /// full-width card in phone landscape; a centered 16:9 card on wide iPad.
    private static func heroSection(
        containerWidth: CGFloat,
        containerHeight: CGFloat,
        sectionInset: CGFloat,
        horizontalSizeClass: UIUserInterfaceSizeClass
    ) -> NSCollectionLayoutSection {
        let height = heroBandHeight(
            containerWidth: containerWidth,
            containerHeight: containerHeight,
            sectionInset: sectionInset,
            horizontalSizeClass: horizontalSizeClass
        )
        let itemSize = NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(1),
            heightDimension: .absolute(max(height, 1))
        )
        let item = NSCollectionLayoutItem(layoutSize: itemSize)
        let group = NSCollectionLayoutGroup.vertical(
            layoutSize: itemSize,
            subitems: [item]
        )
        let section = NSCollectionLayoutSection(group: group)
        section.contentInsets = NSDirectionalEdgeInsets(
            top: 4, leading: sectionInset,
            bottom: 4, trailing: sectionInset
        )
        return section
    }

    /// Stand-in for a section index the layout can't name.
    ///
    /// The provider must not return nil for a section UIKit has content to render:
    /// it raises `NSInternalInconsistencyException` ("Invalid section definition")
    /// rather than skipping the section. This degrades a layout / data-source
    /// disagreement into a hairline row that the next invalidation corrects.
    private static func unknownSection() -> NSCollectionLayoutSection {
        let size = NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(1),
            heightDimension: .absolute(minimumTileSide)
        )
        let item = NSCollectionLayoutItem(layoutSize: size)
        return NSCollectionLayoutSection(
            group: NSCollectionLayoutGroup.horizontal(
                layoutSize: size,
                subitems: [item]
            )
        )
    }

    /// Smallest tile edge the layout will emit.
    private static let minimumTileSide: CGFloat = 1

    /// Item edge for an `n`-up row, floored to a positive value.
    ///
    /// `NSCollectionLayoutDimension.absolute` throws on a non-positive value. The container
    /// width is briefly zero during early layout (and can be tiny in a narrow split-view
    /// column), which made this subtraction go negative and take the app down.
    private static func columnWidth(
        containerWidth: CGFloat,
        sectionInset: CGFloat,
        spacing: CGFloat,
        columns: CGFloat
    ) -> CGFloat {
        let columns = max(columns, 1)
        let totalSpacing = sectionInset * 2 + spacing * (columns - 1)
        let usable = containerWidth - totalSpacing
        return max((usable / columns).rounded(.down), minimumTileSide)
    }

    /// Tools sit on the same column grid as the Show media below them, so the two
    /// bands line up: 2-up for 16:9 Landscape cards, 3-up for 9:16 Vertical ones.
    private static func toolsSection(
        containerWidth: CGFloat,
        sectionInset: CGFloat,
        spacing: CGFloat
    ) -> NSCollectionLayoutSection {
        let columns = homeGridColumnCount(
            containerWidth: containerWidth,
            sectionInset: sectionInset,
            spacing: spacing
        )
        let card = homeTileSize(
            containerWidth: containerWidth,
            sectionInset: sectionInset,
            spacing: spacing
        )
        let itemWidth = card.width
        let itemHeight = card.height

        let itemSize = NSCollectionLayoutSize(
            widthDimension: .absolute(itemWidth),
            heightDimension: .absolute(itemHeight)
        )
        let item = NSCollectionLayoutItem(layoutSize: itemSize)
        let groupSize = NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(1),
            heightDimension: .absolute(itemHeight)
        )
        let group = NSCollectionLayoutGroup.horizontal(
            layoutSize: groupSize,
            repeatingSubitem: item,
            count: columns
        )
        group.interItemSpacing = .fixed(spacing)

        let section = NSCollectionLayoutSection(group: group)
        // Fewer columns than tools means the row wraps.
        section.interGroupSpacing = spacing
        section.contentInsets = NSDirectionalEdgeInsets(
            top: showGridTopMargin, leading: sectionInset,
            bottom: 8, trailing: sectionInset
        )
        return section
    }

    /// Space above the first row of a Show's cards.
    static let showGridTopMargin: CGFloat = 8

    /// Top padding above the Recent Shows header.
    static let showsGridTopInset: CGFloat = 12

    /// Columns for every tile band in the home collection view, from the Display
    /// Mode: 2-up for 16:9 Landscape, 3-up for 9:16 Vertical (4-up when the phone
    /// is turned), gaining columns on iPad up to four, then growing the tile.
    ///
    /// Pass `cardAspect` for a Show's own cards: they take the output's shape
    /// (see `ShowCardShape`), and very wide shapes use fewer columns.
    static func homeGridColumnCount(
        containerWidth: CGFloat,
        sectionInset: CGFloat,
        spacing: CGFloat,
        orientation: ExternalOutputOrientation = ExternalOutputSettings.orientation,
        cardAspect: CGFloat? = nil
    ) -> Int {
        guard let cardAspect else {
            return max(orientation.gridColumnCount(
                forWidth: containerWidth, sectionInset: sectionInset, spacing: spacing
            ), 1)
        }
        let base = ShowCardShape.columnOrientation(forCardAspect: cardAspect)
            .gridColumnCount(
                forWidth: containerWidth, sectionInset: sectionInset, spacing: spacing
            )
        return ShowCardShape.columns(
            base, cardAspect: cardAspect, containerWidth: containerWidth
        )
    }

    /// Tile size for an open Show's grid: 16:9 in Landscape, 9:16 in Vertical,
    /// or `cardAspect` (width ÷ height) when given.
    static func homeTileSize(
        containerWidth: CGFloat,
        sectionInset: CGFloat,
        spacing: CGFloat,
        orientation: ExternalOutputOrientation = ExternalOutputSettings.orientation,
        cardAspect: CGFloat? = nil
    ) -> CGSize {
        let width = columnWidth(
            containerWidth: containerWidth,
            sectionInset: sectionInset,
            spacing: spacing,
            columns: CGFloat(homeGridColumnCount(
                containerWidth: containerWidth,
                sectionInset: sectionInset,
                spacing: spacing,
                orientation: orientation,
                cardAspect: cardAspect
            ))
        )
        let heightOverWidth = cardAspect.map { 1 / $0 }
            ?? orientation.gridCellHeightOverWidth
        let height = max(
            (width * heightOverWidth).rounded(.down), minimumTileSide
        )
        return CGSize(width: width, height: height)
    }

    /// Largest Home Recent tile on a phone turned sideways.
    ///
    /// Display Mode's 2-up / 3-up squares are sized for a tall portrait pane.
    /// On a short landscape phone those same counts made each Show nearly half
    /// the screen. This cap adds columns until the tile fits. 128pt (six-up)
    /// left titles wrapping and fighting the cover; 180pt is four-up on most
    /// phones, with the next row peeking so it reads as scrollable (2026-11-23).
    static let phoneLandscapeRecentMaxTile: CGFloat = 180

    /// Largest Home Recent tile on a wide landscape pane that isn't a phone
    /// (iPad full screen or a wide Split View pane).
    static let wideLandscapeRecentMaxTile: CGFloat = 200

    /// Home Recent on a phone held upright (or as narrow a pane): always 2-up.
    ///
    /// Recent tiles are square whatever the Display Mode, so Vertical's 3-up
    /// left each Show too small to read on a phone (owner's call, 2026-11-13).
    static let phonePortraitRecentColumns = 2

    /// Widest pane that counts as a phone held upright (Pro Max is 440pt).
    static let phonePortraitRecentMaxWidth: CGFloat = 500

    /// Columns for Home Recent: 2-up on a phone held upright, Display Mode's
    /// count elsewhere, plus extra on landscape panes.
    static func homeRecentColumnCount(
        containerWidth: CGFloat,
        containerHeight: CGFloat,
        sectionInset: CGFloat,
        spacing: CGFloat
    ) -> Int {
        if containerWidth > 0, containerWidth < phonePortraitRecentMaxWidth {
            return phonePortraitRecentColumns
        }
        let base = homeGridColumnCount(
            containerWidth: containerWidth,
            sectionInset: sectionInset,
            spacing: spacing
        )
        let maxTile: CGFloat
        if StackedHeroMetrics.isPhoneLandscapePane(
            width: containerWidth, height: containerHeight
        ) {
            maxTile = phoneLandscapeRecentMaxTile
        } else if containerHeight > 0, containerWidth > containerHeight * 1.15 {
            // iPad (or any wide pane) turned sideways: the portrait column count
            // left 250pt+ squares that pushed the rest of Home below the fold.
            maxTile = wideLandscapeRecentMaxTile
        } else {
            return base
        }
        let available = containerWidth - sectionInset * 2
        guard available > 0 else { return base }
        let slot = maxTile + spacing
        let fitted = Int(ceil((available + spacing) / slot))
        return min(max(base, fitted), 8)
    }

    /// Square tile for Home Recent (Landscape + Vertical Shows share one grid).
    static func homeRecentTileSize(
        containerWidth: CGFloat,
        sectionInset: CGFloat,
        spacing: CGFloat,
        containerHeight: CGFloat = 0
    ) -> CGSize {
        let width = columnWidth(
            containerWidth: containerWidth,
            sectionInset: sectionInset,
            spacing: spacing,
            columns: CGFloat(homeRecentColumnCount(
                containerWidth: containerWidth,
                containerHeight: containerHeight,
                sectionInset: sectionInset,
                spacing: spacing
            ))
        )
        return CGSize(width: width, height: width)
    }

    /// Recent Shows on Home: square tiles (both Display Modes) wrapping down the page.
    private static func showsGridSection(
        containerWidth: CGFloat,
        containerHeight: CGFloat,
        sectionInset: CGFloat,
        spacing: CGFloat,
        showsFormatFilter: Bool = false
    ) -> NSCollectionLayoutSection {
        let columns = homeRecentColumnCount(
            containerWidth: containerWidth,
            containerHeight: containerHeight,
            sectionInset: sectionInset,
            spacing: spacing
        )
        let tile = homeRecentTileSize(
            containerWidth: containerWidth,
            sectionInset: sectionInset,
            spacing: spacing,
            containerHeight: containerHeight
        )

        let itemSize = NSCollectionLayoutSize(
            widthDimension: .absolute(tile.width),
            heightDimension: .absolute(tile.height)
        )
        let item = NSCollectionLayoutItem(layoutSize: itemSize)
        let groupSize = NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(1),
            heightDimension: .absolute(tile.height)
        )
        let group = NSCollectionLayoutGroup.horizontal(
            layoutSize: groupSize,
            repeatingSubitem: item,
            count: columns
        )
        group.interItemSpacing = .fixed(spacing)

        let section = NSCollectionLayoutSection(group: group)
        section.interGroupSpacing = spacing
        section.contentInsets = NSDirectionalEdgeInsets(
            top: showsGridTopInset, leading: sectionInset,
            bottom: sectionInset + 8, trailing: sectionInset
        )

        section.boundarySupplementaryItems = [
            Self.sectionHeaderItem(showsFormatFilter: showsFormatFilter)
        ]
        return section
    }

    /// Ribbon thumb edge as a fraction of a Show-grid tile (same aspect).
    static let slideshowRibbonShortSideScale: CGFloat = 0.72

    /// Ribbon thumb size: scaled Show-grid tile (16:9 Landscape / 9:16 Vertical).
    ///
    /// Uses the same column math as the media grid so thumbs stay proportional on
    /// iPad (4-up-then-grow) instead of a fake 3-up of the full pane.
    static func slideshowRibbonThumbSize(
        containerWidth: CGFloat,
        sectionInset: CGFloat,
        spacing: CGFloat,
        orientation: ExternalOutputOrientation = ExternalOutputSettings.orientation
    ) -> CGSize {
        let tile = homeTileSize(
            containerWidth: containerWidth,
            sectionInset: sectionInset,
            spacing: spacing,
            orientation: orientation
        )
        let width = max(
            (tile.width * slideshowRibbonShortSideScale).rounded(.down),
            minimumTileSide
        )
        let height = max(
            (tile.height * slideshowRibbonShortSideScale).rounded(.down),
            minimumTileSide
        )
        return CGSize(width: width, height: height)
    }

    /// Horizontal slide strip while a Slideshow with Live Ribbon is active.
    private static func slideshowRibbonSection(
        containerWidth: CGFloat,
        sectionInset: CGFloat,
        spacing: CGFloat,
        orientation: ExternalOutputOrientation
    ) -> NSCollectionLayoutSection {
        let thumb = slideshowRibbonThumbSize(
            containerWidth: containerWidth,
            sectionInset: sectionInset,
            spacing: spacing,
            orientation: orientation
        )

        let itemSize = NSCollectionLayoutSize(
            widthDimension: .absolute(thumb.width),
            heightDimension: .absolute(thumb.height)
        )
        let item = NSCollectionLayoutItem(layoutSize: itemSize)
        let groupSize = NSCollectionLayoutSize(
            widthDimension: .absolute(thumb.width),
            heightDimension: .absolute(thumb.height)
        )
        let group = NSCollectionLayoutGroup.horizontal(
            layoutSize: groupSize,
            subitems: [item]
        )

        let section = NSCollectionLayoutSection(group: group)
        section.orthogonalScrollingBehavior = .continuous
        section.interGroupSpacing = spacing
        section.contentInsets = NSDirectionalEdgeInsets(
            top: 4, leading: sectionInset,
            bottom: 4, trailing: sectionInset
        )
        // No title row — the live hero already identifies the slideshow.
        return section
    }

    /// Nominal Home section-header height (Recent Shows title); empty-state offset.
    static let sectionHeaderEstimatedHeight: CGFloat = 44
    /// Title + All / Landscape / Vertical chips.
    static let sectionHeaderWithFilterEstimatedHeight: CGFloat = 92

    private static func sectionHeaderItem(
        showsFormatFilter: Bool = false
    ) -> NSCollectionLayoutBoundarySupplementaryItem {
        let height = showsFormatFilter
            ? sectionHeaderWithFilterEstimatedHeight
            : sectionHeaderEstimatedHeight
        let headerSize = NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(1),
            heightDimension: .estimated(height)
        )
        return NSCollectionLayoutBoundarySupplementaryItem(
            layoutSize: headerSize,
            elementKind: UICollectionView.elementKindSectionHeader,
            alignment: .top
        )
    }

    /// Vertical grid of Show media: cards take the output picture's shape
    /// (a custom screen size included), with fewer columns when very wide.
    private static func showMediaSection(
        containerWidth: CGFloat,
        sectionInset: CGFloat,
        spacing: CGFloat
    ) -> NSCollectionLayoutSection {
        let cardAspect = ShowCardShape.current
        let columns = homeGridColumnCount(
            containerWidth: containerWidth,
            sectionInset: sectionInset,
            spacing: spacing,
            cardAspect: cardAspect
        )
        let tile = homeTileSize(
            containerWidth: containerWidth,
            sectionInset: sectionInset,
            spacing: spacing,
            cardAspect: cardAspect
        )
        // Each card's name sits on a line under its picture.
        let cellHeight = tile.height + LibraryThumbnailCell.nameLineHeight

        let itemSize = NSCollectionLayoutSize(
            widthDimension: .absolute(tile.width),
            heightDimension: .absolute(cellHeight)
        )
        let item = NSCollectionLayoutItem(layoutSize: itemSize)
        let groupSize = NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(1),
            heightDimension: .absolute(cellHeight)
        )
        let group = NSCollectionLayoutGroup.horizontal(
            layoutSize: groupSize,
            repeatingSubitem: item,
            count: columns
        )
        group.interItemSpacing = .fixed(spacing)

        let section = NSCollectionLayoutSection(group: group)
        section.interGroupSpacing = spacing
        section.contentInsets = NSDirectionalEdgeInsets(
            top: showGridTopMargin, leading: sectionInset,
            bottom: sectionInset, trailing: sectionInset
        )
        return section
    }
}
