//
//  LibraryGridViewController+ChromeLayout.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Hero / Grid Chrome (stacked vs side-by-side)

extension LibraryGridViewController {

    /// Side-by-side chrome: phone landscape (compact height) or a wide pane
    /// (iPad landscape, or a rotation frame whose bounds have already flipped).
    var prefersSideBySideChrome: Bool {
        Self.prefersSideBySideChrome(
            showsLiveHero: showsLiveHero,
            verticalSizeClass: traitCollection.verticalSizeClass,
            horizontalSizeClass: traitCollection.horizontalSizeClass,
            bounds: view.bounds.size
        )
    }

    /// Vertical filmstrip beside the preview. Reserved for future use; iPad and
    /// phone always dock the live ribbon under the main preview.
    var usesVerticalDockedRibbon: Bool {
        Self.usesVerticalDockedRibbon(
            isSideBySide: isSideBySideChrome,
            horizontalSizeClass: traitCollection.horizontalSizeClass
        )
    }

    /// Whether live chrome should run side-by-side for the given traits and pane.
    ///
    /// Compact height is phone landscape. `width > height` covers iPad landscape
    /// and a rotation frame where bounds have flipped but `verticalSizeClass`
    /// is still `.regular` — that lag used to keep the stacked (centered) hero
    /// and hide the left-aligned preview.
    static func prefersSideBySideChrome(
        showsLiveHero: Bool,
        verticalSizeClass: UIUserInterfaceSizeClass,
        horizontalSizeClass: UIUserInterfaceSizeClass,
        bounds: CGSize
    ) -> Bool {
        _ = horizontalSizeClass
        guard showsLiveHero else { return false }
        if verticalSizeClass == .compact { return true }
        return bounds.width > bounds.height
    }

    /// Always false: live ribbon docks under the preview on every device.
    static func usesVerticalDockedRibbon(
        isSideBySide: Bool,
        horizontalSizeClass: UIUserInterfaceSizeClass
    ) -> Bool {
        _ = isSideBySide
        _ = horizontalSizeClass
        return false
    }

    /// Shows or hides the live hero for the current mode and relays out around it.
    ///
    /// Hiding parks any embedded web preview so a hidden view can't hold the warm
    /// session, and drops the collapse transform so re-showing starts expanded.
    /// Always re-applies the Home vs Show visibility — never leave a live preview
    /// sitting on top of the Home marketing carousel.
    func updateHeroVisibility() {
        let shouldHide = !showsLiveHero
        let visibilityChanged = liveHeader.isHidden != shouldHide
        liveHeader.isHidden = shouldHide
        liveHeader.isUserInteractionEnabled = !shouldHide
        if shouldHide {
            liveHeader.clearWebPreview(parking: true)
            liveHeader.clearScreensaverPreview()
            liveHeader.clearCameraPreview()
            liveHeader.transform = .identity
            liveHeader.applyCollapse(progress: 0, scale: 1)
            heroCollapseProgress = 0
            refreshForeignLivePreview()
        }
        // Always relayout when hiding — a stuck visible hero can already report
        // `isHidden == true` after a partial teardown (See All page-sheet dismiss
        // often skips `viewWillAppear`), and skipping layout leaves it on screen.
        syncLiveControlsRow()
        guard visibilityChanged || shouldHide else { return }
        // Force the guarded work in `updateChromeLayoutIfNeeded` to run: the axis
        // and the grid's top inset both depend on whether the hero is on screen.
        lastLayoutWidth = 0
        lastLayoutHeight = 0
        updateChromeLayoutIfNeeded()
    }

    /// Home-only: force the live preview off the marketing carousel.
    ///
    /// Call after leaving a Show, when See All dismisses, and on appear while Home
    /// is showing — page sheets often skip `viewWillAppear` on the presenter.
    func enforceHomeLiveHeroTeardownIfNeeded() {
        guard !isShowMode else { return }
        isLogoSelected = false
        updateHeroVisibility()
        applyHeroChrome()
        refreshLiveHeader()
    }

    /// Switches stacked ↔ side-by-side and resizes the hero when geometry changes.
    func updateChromeLayoutIfNeeded() {
        let width = view.bounds.width
        let height = view.bounds.height
        guard width > 0, height > 0 else { return }

        let sideBySide = prefersSideBySideChrome
        let axisChanged = sideBySide != isSideBySideChrome
        let sizeChanged = abs(width - lastLayoutWidth) > 0.5
            || abs(height - lastLayoutHeight) > 0.5
        guard axisChanged || sizeChanged else { return }

        lastLayoutWidth = width
        lastLayoutHeight = height

        if axisChanged {
            applyChromeAxis(sideBySide: sideBySide)
            // Hero/ribbon width changes with the axis; keep Show layout current.
            applyShowPageLayout()
            if isShowMode {
                showCollectionView.reloadData()
            }
        }
        syncHomeHeroVisibility()
        syncLiveControlsRow()
        applyHeroChrome()
        invalidatePageLayouts()
    }

    /// iPhone turned sideways: drop the Home carousel so Recent fills the short screen.
    ///
    /// The data source and the layout both read `hidesHomeHero`, so the section
    /// list changes for both at once and the reload keeps them in step.
    private func syncHomeHeroVisibility() {
        let hides = traitCollection.userInterfaceIdiom == .phone
            && view.bounds.width > view.bounds.height
        guard hides != hidesHomeHero else { return }
        hidesHomeHero = hides
        homeCollectionView.reloadData()
    }

    /// Applies Landscape vs Vertical chrome and reloads the active mode's library.
    func applyLayoutMode() {
        let modeBefore = store.activeLibraryMode
        // End arrange/select first so store delegates are not skipped mid-swap.
        if isArranging {
            cancelArranging()
        }
        if isSelecting {
            cancelSelecting()
        }
        // Sync swaps buckets and reloads via store delegates when the mode changed.
        store.syncLibraryModeFromSettings()
        applyHeroChrome()
        invalidatePageLayouts()
        // Avoid a second reloadData on top of the bucket-swap delegate cascade.
        if store.activeLibraryMode == modeBefore {
            reloadLibraryGrid()
        }
    }

    /// Sizes the live hero for the active chrome axis and Display Mode, instantly.
    ///
    /// Callers should use `applyHeroChrome()`, which animates the pass when the
    /// docked ribbon is appearing or disappearing under an on-screen hero.
    func applyHeroChromeNow() {
        // Home keeps the marketing carousel only — never size/front the live preview.
        guard showsLiveHero else {
            liveHeader.isHidden = true
            liveHeader.clearWebPreview(parking: true)
            liveHeader.clearScreensaverPreview()
            liveHeader.clearCameraPreview()
            updateLiveHeroBackdrop()
            layoutHeroTransportBar()
            layoutHeroScoreRow()
            layoutHeroLiveRow()
            syncHeroOverlayInsets(preservingProgress: currentHeroScrollProgress())
            updateHeroCollapse()
            layoutDockedSlideshowRibbon()
            layoutLiveNoteCard()
            return
        }
        // Use the applied axis (`isSideBySideChrome`), not traits alone — traits can
        // flip before bounds/constraints catch up (e.g. cold launch in landscape).
        if isSideBySideChrome {
            applySideBySideHeroChrome()
        } else {
            applyStackedHeroChrome()
        }
        updateLiveHeroBackdrop()
        layoutHeroTransportBar()
        layoutHeroScoreRow()
        layoutHeroLiveRow()
        syncHeroOverlayInsets(preservingProgress: currentHeroScrollProgress())
        updateHeroCollapse()
        layoutDockedSlideshowRibbon()
        layoutLiveNoteCard()
    }

    /// How far the grid has scrolled into content (0 = top).
    func currentHeroScrollProgress() -> CGFloat {
        collectionView.contentOffset.y + collectionView.adjustedContentInset.top
    }

    /// Largest legal content progress for the current insets and content size.
    func maxVerticalScroll() -> CGFloat {
        let viewport = collectionView.bounds.height
            - collectionView.adjustedContentInset.top
            - collectionView.adjustedContentInset.bottom
        return max(0, collectionView.contentSize.height - viewport)
    }

    /// Re-measures the floating banner stack and gives the grid matching scroll room.
    ///
    /// Without it the sync banner sat on top of the last row with no way to scroll
    /// those tiles clear — in phone landscape that is a third of the visible grid.
    func syncBottomChromeReserve() {
        var reserve: CGFloat = 0
        if let bottomChrome,
           bottomChrome.arrangedSubviews.contains(where: { !$0.isHidden && $0.alpha > 0.01 }) {
            reserve = bottomChrome.bounds.height + 8
        }
        guard abs(reserve - bottomChromeReserve) > 0.5 else { return }
        bottomChromeReserve = reserve
        syncHeroOverlayInsets(preservingProgress: currentHeroScrollProgress())
    }

    /// Top content inset so the grid starts below the pinned hero (0 in landscape).
    ///
    /// The inset stays at the expanded footprint so tiles scroll under the card.
    /// Growing it for a note or ribbon moves the first row only when the grid
    /// is already at the top; a scrolled grid keeps its offset.
    /// - Parameter preservingProgress: Scroll progress sampled before this pass.
    func syncHeroOverlayInsets(preservingProgress: CGFloat) {
        let chrome = (isSideBySideChrome || !showsLiveHero)
            ? 0
            : expandedHeroOverlayInset()
        let top = chrome
        // Home already pads via section insets + safe area; the extra sectionInset
        // on contentInset.bottom was a ~16pt dead scroll bump. Show mode still
        // wants that breathing room under the last media row.
        let bottom = (isShowMode
            ? miniPlayerBottomInset + sectionInset
            : miniPlayerBottomInset) + bottomChromeReserve

        var inset = collectionView.contentInset
        let topChanged = abs(inset.top - top) > 0.5
        let bottomChanged = abs(inset.bottom - bottom) > 0.5
        // Sample before the inset write. UIKit may move the offset itself when
        // the inset changes, and that is the jump this pass has to undo.
        let previousOffsetY = collectionView.contentOffset.y
        inset.top = top
        inset.bottom = bottom
        collectionView.contentInset = inset
        collectionView.verticalScrollIndicatorInsets.top = top
        collectionView.verticalScrollIndicatorInsets.bottom = miniPlayerBottomInset

        if topChanged || bottomChanged {
            applyHeroOverlayContentOffset(
                previousOffsetY: previousOffsetY,
                preservingProgress: preservingProgress,
                topInsetChanged: topChanged
            )
        }

        // Keep the empty-state hint below the floating hero / Recent Shows row.
        if !isShowMode {
            updateEmptyState()
        } else if !isSideBySideChrome {
            emptyTopConstraint?.constant = top + 24
        }
    }

    /// Black band the plate and the grid's resting inset add below the
    /// bottom-most piece of live chrome.
    ///
    /// Under the hero card that is `heroBottomPadding`. A docked ribbon already
    /// carries `slideshowRibbonBottomPadding` inside its own height, so the plate
    /// stops at the strip's edge instead — stacking both left a dead black band
    /// under the thumbs taller than the thumbs' own breathing room.
    var liveChromeBottomPadding: CGFloat {
        Self.liveChromeBottomPadding(
            heroBottomPadding: heroBottomPadding,
            ribbonDocked: docksLiveSlideshowRibbon,
            noteDocked: showsLiveNote,
            liveRowDocked: heroLiveRowHeight > 0
        )
    }

    /// Black band under the hero card, or 0 when a padded ribbon is docked.
    ///
    /// The note card sits below both and carries no padding of its own, so it
    /// restores the band whenever it is showing.
    static func liveChromeBottomPadding(
        heroBottomPadding: CGFloat,
        ribbonDocked: Bool,
        noteDocked: Bool = false,
        liveRowDocked: Bool = false
    ) -> CGFloat {
        // The live row carries the gap under its tabs itself.
        if liveRowDocked { return 0 }
        if noteDocked { return heroBottomPadding }
        return ribbonDocked ? 0 : heroBottomPadding
    }

    /// Expanded hero height + docked ribbon + breathing room under them.
    /// Derived from geometry rather than measured bounds so a Display Mode
    /// change can't leave a stale inset.
    func expandedHeroOverlayInset() -> CGFloat {
        var inset = headerInset + liveControlsExtent + estimatedExpandedHeroHeight()
            + heroTransportBarHeight + heroScoreRowHeight
            + heroLiveRowHeight + liveChromeBottomPadding
        if docksLiveSlideshowRibbon {
            let thumb = Self.slideshowRibbonThumbSize(
                containerWidth: ribbonThumbContainerWidth(),
                sectionInset: sectionInset,
                spacing: interitemSpacing,
                orientation: ribbonThumbOrientation
            )
            inset += Self.sideBySideGutter
                + Self.dockedSlideshowRibbonHeight(thumbHeight: thumb.height)
        }
        if showsLiveNote {
            inset += Self.liveNoteTopGap(ribbonDocked: docksLiveSlideshowRibbon)
                + measuredLiveNoteHeight()
        }
        // The grid's own top margin is already inside the live row's gap.
        if heroLiveRowHeight > 0 {
            inset -= Self.showGridTopMargin
        }
        return inset
    }

    /// Width ÷ height of the live preview: the output picture's own shape, so a
    /// custom screen size or an odd-shaped screen (an LED wall) is mirrored
    /// truly. 16:9 in Landscape and 9:16 in Vertical otherwise.
    var heroAspect: CGFloat {
        let aspect = ExternalOutputSettings.outputAspectRatio
        return aspect > 0 ? aspect : ExternalOutputSettings.orientation.aspectRatio
    }

    /// Stacked hero size for the output's shape (see `StackedHeroMetrics.stackedSize`).
    private func stackedHeroSize() -> (size: CGSize, isFullBleed: Bool) {
        let aspect = heroAspect
        return StackedHeroMetrics.stackedSize(
            bleedWidth: max(0, view.bounds.width - headerInset * 2),
            maxHeight: stackedHeroMaxHeight(aspectWidthOverHeight: aspect),
            aspect: aspect
        )
    }

    /// Estimated stacked hero height before the first layout pass.
    func estimatedExpandedHeroHeight() -> CGFloat {
        stackedHeroSize().size.height
    }

    /// Stacked hero width, from geometry rather than measured bounds.
    func estimatedExpandedHeroWidth() -> CGFloat {
        stackedHeroSize().size.width
    }

    /// Stacked live-preview height for this pane and Display Mode aspect.
    private func stackedHeroMaxHeight(aspectWidthOverHeight: CGFloat) -> CGFloat {
        StackedHeroMetrics.maxHeight(
            containerSize: view.bounds.size,
            horizontalSizeClass: traitCollection.horizontalSizeClass,
            headerInset: headerInset,
            safeAreaInsets: view.safeAreaInsets,
            aspectWidthOverHeight: aspectWidthOverHeight
        )
    }

    // MARK: - Private

    static let sideBySideGutter: CGFloat = 12
    /// Keeps the grid usable when the 16:9 hero would otherwise dominate (phone).
    static let sideBySideMinGridWidth: CGFloat = 300
    /// Regular-width panes keep a wider trailing grid so 4-up tiles stay usable.
    static let sideBySideRegularMinGridWidth: CGFloat = 420
    static let sideBySideMaxHeroWidthFraction: CGFloat = 0.46
    /// Soft ceiling on iPad so the leading preview cannot swallow the grid.
    static let sideBySideRegularMaxHeroWidthFraction: CGFloat = 0.58

    /// Minimum trailing-grid width for the current size class.
    static func sideBySideMinGridWidth(
        horizontalSizeClass: UIUserInterfaceSizeClass
    ) -> CGFloat {
        horizontalSizeClass == .regular
            ? sideBySideRegularMinGridWidth
            : sideBySideMinGridWidth
    }

    private func applyChromeAxis(sideBySide: Bool) {
        isSideBySideChrome = sideBySide
        deactivateHeroSizeConstraints()
        if sideBySide {
            updateHeroCollapse()
            NSLayoutConstraint.deactivate(portraitChromeConstraints)
            NSLayoutConstraint.activate(landscapeChromeConstraints)
            if showsLiveHero {
                view.bringSubviewToFront(liveHeader)
            }
        } else {
            NSLayoutConstraint.deactivate(landscapeChromeConstraints)
            NSLayoutConstraint.deactivate(verticalDockedRibbonConstraints)
            landscapeGridLeadingFromHeroConstraint?.isActive = false
            landscapeGridLeadingFromRibbonConstraint?.isActive = false
            NSLayoutConstraint.activate(portraitChromeConstraints)
            if showsLiveHero {
                view.bringSubviewToFront(liveHeader)
                if docksLiveSlideshowRibbon {
                    view.bringSubviewToFront(slideshowRibbonView)
                }
            }
        }
        applyDockedRibbonChromeAxis()
        updateLiveHeroBackdrop()
    }

    /// Pins the docked ribbon under the hero (portrait + landscape).
    ///
    /// The strip always sits below the preview. Vertical beside-preview pins stay
    /// inactive so a parked zero-height ribbon cannot collapse the hero height.
    func applyDockedRibbonChromeAxis() {
        NSLayoutConstraint.deactivate(verticalDockedRibbonConstraints)
        landscapeGridLeadingFromRibbonConstraint?.isActive = false
        if isSideBySideChrome {
            landscapeGridLeadingFromHeroConstraint?.isActive = true
            NSLayoutConstraint.activate(horizontalDockedRibbonConstraints)
        } else {
            landscapeGridLeadingFromHeroConstraint?.isActive = false
            // Portrait already includes horizontal ribbon pins.
        }
    }

    private func deactivateHeroSizeConstraints() {
        heroLeadingConstraint?.isActive = false
        heroTrailingConstraint?.isActive = false
        heroCenterXConstraint?.isActive = false
        heroWidthConstraint?.isActive = false
        heroHeightConstraint?.isActive = false
    }

    /// Black plate under the portrait live card; hidden on Home and in landscape.
    func updateLiveHeroBackdrop() {
        let show = LiveHeroBackdrop.isVisible(
            showsLiveHero: showsLiveHero,
            isSideBySideChrome: isSideBySideChrome
        )
        heroSpacer.isHidden = !show
        guard show else { return }
        view.insertSubview(heroSpacer, belowSubview: liveHeader)
        // The plate runs up to the top of the page, behind the button row.
        if let row = liveControlsRow, row.superview === view {
            view.bringSubviewToFront(row)
        }
    }

    /// Portrait: full-bleed hero in the output's shape, or a capped centered one
    /// when that would be too tall (Vertical, a tall wall, wide panes).
    /// Always the expanded size — tiles scroll under this card.
    func applyStackedHeroChrome() {
        // Don't promote a hidden live preview over Home's marketing carousel.
        guard showsLiveHero else { return }
        view.bringSubviewToFront(liveHeader)
        let stacked = stackedHeroSize()
        if stacked.isFullBleed {
            applyFullBleedHero(aspectWidthOverHeight: heroAspect)
        } else {
            applyCappedHero(size: stacked.size)
        }
    }

    /// Landscape: aspect-fit hero in the leading column (top-aligned).
    private func applySideBySideHeroChrome() {
        deactivateHeroSizeConstraints()
        heroWidthConstraint?.isActive = true
        view.bringSubviewToFront(liveHeader)

        let safe = view.safeAreaInsets
        var availableWidth = max(
            0,
            view.bounds.width - safe.left - safe.right - headerInset
                - Self.sideBySideGutter
        )
        // Leave room under the preview if a docked mini player reserve is set.
        let miniReserve: CGFloat = sideBySideMiniPlayerHeight > 0
            ? Self.sideBySideGutter + sideBySideMiniPlayerHeight
            : 0
        var availableHeight = max(
            0,
            view.bounds.height - safe.top - safe.bottom
                - headerInset - liveControlsExtent - 8 - miniReserve
        )
        let aspect = heroAspect
        // Plus/Max landscape is `.regular` width — still phone chrome, not iPad.
        let sizeClass = traitCollection.verticalSizeClass == .compact
            ? UIUserInterfaceSizeClass.compact
            : traitCollection.horizontalSizeClass
        let minGrid = Self.sideBySideMinGridWidth(horizontalSizeClass: sizeClass)

        var hero = sideBySideHeroSize(
            availableWidth: availableWidth,
            availableHeight: availableHeight,
            aspect: aspect,
            horizontalSizeClass: sizeClass
        )
        // Judged on the preview before the row takes its height: a preview the
        // row would squeeze below the minimum still gets it.
        sideBySideTransportBarFits = Self.heroTransportBarFits(heroWidth: hero.width)
        if liveHeader.wantsDetachedTransport, sideBySideTransportBarFits {
            availableHeight = max(0, availableHeight - PlaybackControlsView.barHeight)
            hero = sideBySideHeroSize(
                availableWidth: availableWidth,
                availableHeight: availableHeight,
                aspect: aspect,
                horizontalSizeClass: sizeClass
            )
        }
        let rowsHeight = heroScoreRowHeight + heroLiveRowHeight
        if rowsHeight > 0 {
            availableHeight = max(0, availableHeight - rowsHeight)
            hero = sideBySideHeroSize(
                availableWidth: availableWidth,
                availableHeight: availableHeight,
                aspect: aspect,
                horizontalSizeClass: sizeClass
            )
        }
        if docksLiveSlideshowRibbon {
            if usesVerticalDockedRibbon {
                // Two-pass: size thumbs from the trailing grid, then reserve width.
                let gridWidth = max(
                    minGrid,
                    availableWidth - hero.width - Self.sideBySideGutter
                )
                let thumb = Self.slideshowRibbonThumbSize(
                    containerWidth: gridWidth,
                    sectionInset: sectionInset,
                    spacing: interitemSpacing,
                    orientation: ribbonThumbOrientation
                )
                availableWidth = max(
                    0,
                    availableWidth - Self.sideBySideGutter - thumb.width
                )
                hero = sideBySideHeroSize(
                    availableWidth: availableWidth,
                    availableHeight: availableHeight,
                    aspect: aspect,
                    horizontalSizeClass: sizeClass
                )
            } else {
                let thumb = Self.slideshowRibbonThumbSize(
                    containerWidth: ribbonThumbContainerWidth(
                        sideBySideHeroWidth: hero.width
                    ),
                    sectionInset: sectionInset,
                    spacing: interitemSpacing,
                    orientation: ribbonThumbOrientation
                )
                availableHeight = max(
                    0,
                    availableHeight - Self.sideBySideGutter
                        - Self.dockedSlideshowRibbonHeight(thumbHeight: thumb.height)
                )
                hero = sideBySideHeroSize(
                    availableWidth: availableWidth,
                    availableHeight: availableHeight,
                    aspect: aspect,
                    horizontalSizeClass: sizeClass
                )
            }
        }
        if showsLiveNote {
            // Measure against the hero width this pass just settled on; the
            // card spans the preview, so its height follows that column. Always
            // the collapsed height: expanding never shrinks the preview.
            let noteHeight = liveNoteCard.collapsedHeight(forWidth: hero.width)
            if noteHeight > 0 {
                let columnHeight = max(
                    0,
                    availableHeight
                        - Self.liveNoteTopGap(ribbonDocked: docksLiveSlideshowRibbon)
                )
                availableHeight = max(0, columnHeight - noteHeight)
                hero = sideBySideHeroSize(
                    availableWidth: availableWidth,
                    availableHeight: availableHeight,
                    aspect: aspect,
                    horizontalSizeClass: sizeClass
                )
                sideBySideLiveNoteMaxHeight = Self.sideBySideLiveNoteMaxHeight(
                    columnHeight: columnHeight,
                    heroHeight: hero.height
                )
            }
        }

        heroWidthConstraint?.constant = hero.width
        let heightConstraint = liveHeader.heightAnchor.constraint(
            equalToConstant: hero.height
        )
        heightConstraint.isActive = true
        heroHeightConstraint = heightConstraint
    }

    /// Aspect-fit hero that leaves a usable trailing grid.
    ///
    /// Phone keeps the 0.46 width fraction. Regular-width (iPad) panes use a
    /// wider min grid and a softer 0.58 ceiling so the preview can grow without
    /// crushing 4-up Show tiles.
    static func sideBySideHeroSize(
        availableWidth: CGFloat,
        availableHeight: CGFloat,
        aspect: CGFloat,
        horizontalSizeClass: UIUserInterfaceSizeClass,
        containerWidth: CGFloat,
        minGridWidth: CGFloat? = nil,
        maxHeroWidthFraction: CGFloat? = nil
    ) -> CGSize {
        let minGrid = minGridWidth
            ?? sideBySideMinGridWidth(horizontalSizeClass: horizontalSizeClass)
        let fraction = maxHeroWidthFraction ?? (
            horizontalSizeClass == .regular
                ? sideBySideRegularMaxHeroWidthFraction
                : sideBySideMaxHeroWidthFraction
        )
        var heroHeight = availableHeight
        var heroWidth = (heroHeight * aspect).rounded(.down)
        let maxWidth = min(
            availableWidth - minGrid,
            (containerWidth * fraction).rounded(.down)
        )
        if maxWidth > 0, heroWidth > maxWidth {
            heroWidth = maxWidth
            heroHeight = (heroWidth / aspect).rounded(.down)
        }
        return CGSize(width: max(120, heroWidth), height: max(68, heroHeight))
    }

    private func sideBySideHeroSize(
        availableWidth: CGFloat,
        availableHeight: CGFloat,
        aspect: CGFloat,
        horizontalSizeClass: UIUserInterfaceSizeClass
    ) -> CGSize {
        Self.sideBySideHeroSize(
            availableWidth: availableWidth,
            availableHeight: availableHeight,
            aspect: aspect,
            horizontalSizeClass: horizontalSizeClass,
            containerWidth: view.bounds.width
        )
    }

    /// Container width used to size ribbon thumbs relative to the Show grid.
    func ribbonThumbContainerWidth(sideBySideHeroWidth: CGFloat? = nil) -> CGFloat {
        if isSideBySideChrome {
            let safe = view.safeAreaInsets
            let heroWidth = sideBySideHeroWidth
                ?? heroWidthConstraint?.constant
                ?? liveHeader.bounds.width
            let minGrid = Self.sideBySideMinGridWidth(
                horizontalSizeClass: traitCollection.verticalSizeClass == .compact
                    ? .compact
                    : traitCollection.horizontalSizeClass
            )
            var width = view.bounds.width - safe.left - safe.right
                - headerInset - Self.sideBySideGutter - max(0, heroWidth)
            if usesVerticalDockedRibbon, docksLiveSlideshowRibbon {
                // Approximate ribbon width as a scaled grid tile of the remainder.
                let provisional = Self.slideshowRibbonThumbSize(
                    containerWidth: max(minGrid, width),
                    sectionInset: sectionInset,
                    spacing: interitemSpacing,
                    orientation: ribbonThumbOrientation
                )
                width -= Self.sideBySideGutter + provisional.width
            }
            return max(0, width)
        }
        return view.bounds.width
    }

    /// Centers a fixed-size hero (Vertical and tall screens; any shape on wide panes).
    private func applyCappedHero(size: CGSize) {
        deactivateHeroSizeConstraints()
        heroCenterXConstraint?.isActive = true
        heroWidthConstraint?.isActive = true
        heroWidthConstraint?.constant = size.width
        let heightConstraint = liveHeader.heightAnchor.constraint(equalToConstant: size.height)
        heightConstraint.isActive = true
        heroHeightConstraint = heightConstraint
    }

    /// Pins the hero leading/trailing with its height following the output's shape.
    private func applyFullBleedHero(aspectWidthOverHeight: CGFloat) {
        deactivateHeroSizeConstraints()
        heroLeadingConstraint?.isActive = true
        heroTrailingConstraint?.isActive = true
        let aspect = liveHeader.heightAnchor.constraint(
            equalTo: liveHeader.widthAnchor, multiplier: 1 / aspectWidthOverHeight
        )
        aspect.isActive = true
        heroHeightConstraint = aspect
    }
}
