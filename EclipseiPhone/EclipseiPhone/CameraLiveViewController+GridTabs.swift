//
//  CameraLiveViewController+GridTabs.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Grid Tabs (All · Frames · Pictures · Captured)

/// Which cards the upright camera grid shows. The first card (what is on the
/// TV) stays on every tab.
enum CameraGridFilter: Int, CaseIterable {
    case all
    case frames
    case pictures
    case captured

    var title: String {
        switch self {
        case .all: return "All"
        case .frames: return "Frames"
        case .pictures: return "Pictures"
        case .captured: return "Captured"
        }
    }

    /// Words for a tab with no cards of its own.
    var emptyText: String? {
        switch self {
        case .all, .pictures: return nil
        case .frames: return "No frames on the camera yet. Add one from the pictures button."
        case .captured: return "Photos and videos you take here show up in this tab."
        }
    }

    /// Captured needs a Show: what is shot outside one is not a card anywhere.
    static func offered(hasShow: Bool) -> [CameraGridFilter] {
        hasShow ? allCases : allCases.filter { $0 != .captured }
    }
}

extension CameraLiveViewController {

    /// Height of the tab row above the grid.
    static let gridTabsHeight: CGFloat = 32
    /// Gap between the tab row and the first row of cards.
    static let gridTabsGap: CGFloat = 10

    /// Builds the tab row (called from `viewDidLoad`).
    func setupGridTabs() {
        gridTabsView.axis = .horizontal
        gridTabsView.spacing = 8
        gridTabsView.alignment = .fill
        gridTabsView.isHidden = true
        gridTabsView.translatesAutoresizingMaskIntoConstraints = true
        view.addSubview(gridTabsView)

        gridEmptyLabel.font = .preferredFont(forTextStyle: .footnote)
        gridEmptyLabel.adjustsFontForContentSizeCategory = true
        gridEmptyLabel.textColor = UIColor.white.withAlphaComponent(0.6)
        gridEmptyLabel.numberOfLines = 0
        gridEmptyLabel.textAlignment = .center
        gridEmptyLabel.isHidden = true
        view.addSubview(gridEmptyLabel)

        rebuildGridTabs()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(capturesDidChange),
            name: CaptureStore.didChangeNotification,
            object: nil
        )
    }

    /// The tabs on offer here: Captured only when the camera came from a Show.
    var offeredGridFilters: [CameraGridFilter] {
        CameraGridFilter.offered(hasShow: captureDestinationShowId != nil)
    }

    /// One capsule button per tab. Rebuilt only when the set of tabs changes.
    func rebuildGridTabs() {
        let filters = offeredGridFilters
        if !filters.contains(gridFilter) { gridFilter = .all }
        let current = gridTabsView.arrangedSubviews.map(\.tag)
        if current != filters.map(\.rawValue) {
            gridTabsView.arrangedSubviews.forEach { $0.removeFromSuperview() }
            for filter in filters {
                let button = UIButton(type: .system)
                button.tag = filter.rawValue
                button.addTarget(self, action: #selector(gridTabTapped(_:)), for: .touchUpInside)
                gridTabsView.addArrangedSubview(button)
            }
        }
        styleGridTabs()
    }

    private func styleGridTabs() {
        for case let button as UIButton in gridTabsView.arrangedSubviews {
            guard let filter = CameraGridFilter(rawValue: button.tag) else { continue }
            let selected = filter == gridFilter
            var config = UIButton.Configuration.filled()
            config.cornerStyle = .capsule
            config.title = filter.title
            config.baseBackgroundColor = selected
                ? .white : UIColor.white.withAlphaComponent(0.14)
            config.baseForegroundColor = selected ? .black : .white
            config.contentInsets = NSDirectionalEdgeInsets(
                top: 6, leading: 14, bottom: 6, trailing: 14
            )
            config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer {
                var attrs = $0
                attrs.font = .systemFont(ofSize: 14, weight: .semibold)
                return attrs
            }
            button.configuration = config
            button.accessibilityTraits = selected ? [.button, .selected] : .button
        }
    }

    @objc private func gridTabTapped(_ sender: UIButton) {
        guard let filter = CameraGridFilter(rawValue: sender.tag), filter != gridFilter else { return }
        gridFilter = filter
        Haptics.selection()
        styleGridTabs()
        thumbGridView.reloadData()
        thumbGridView.setContentOffset(.zero, animated: false)
        view.setNeedsLayout()
    }

    @objc private func capturesDidChange() {
        thumbGridView.reloadData()
        view.setNeedsLayout()
    }

    /// Places the tab row at the top of the grid band and returns what is left
    /// for the cards.
    func layoutGridTabs(in band: CGRect) -> CGRect {
        rebuildGridTabs()
        gridTabsView.isHidden = false
        let inset = Self.thumbGridSectionInset
        let fitting = gridTabsView.systemLayoutSizeFitting(
            CGSize(width: UIView.layoutFittingCompressedSize.width, height: Self.gridTabsHeight)
        )
        gridTabsView.frame = CGRect(
            x: band.minX + inset,
            y: band.minY,
            width: min(fitting.width, band.width - 2 * inset),
            height: Self.gridTabsHeight
        )
        view.bringSubviewToFront(gridTabsView)
        let used = Self.gridTabsHeight + Self.gridTabsGap
        return CGRect(
            x: band.minX, y: band.minY + used,
            width: band.width, height: max(0, band.height - used)
        )
    }

    /// Shows the tab's own words when it has no cards besides the live one.
    func layoutGridEmptyLabel(in cards: CGRect, tile: CGSize) {
        let own = thumbGridItems.filter { $0 != .program }
        guard own.isEmpty, let text = gridFilter.emptyText else {
            gridEmptyLabel.isHidden = true
            return
        }
        gridEmptyLabel.text = text
        gridEmptyLabel.isHidden = false
        let inset = Self.thumbGridSectionInset
        let top = cards.minY + (showsLiveOutputCard ? tile.height + Self.thumbGridSpacing : 0)
        let width = cards.width - 2 * inset
        let height = gridEmptyLabel.sizeThatFits(
            CGSize(width: width, height: .greatestFiniteMagnitude)
        ).height
        gridEmptyLabel.frame = CGRect(x: cards.minX + inset, y: top + 8, width: width, height: height)
        view.bringSubviewToFront(gridEmptyLabel)
    }

    func hideGridTabs() {
        gridTabsView.isHidden = true
        gridEmptyLabel.isHidden = true
    }

    // MARK: Captured cards

    /// Library ids of what was shot into this Show, newest first, for cards that
    /// the library still holds.
    var capturedCardIds: [String] {
        guard let showId = captureDestinationShowId else { return [] }
        return CaptureStore.shared.capturesForCurrentMode
            .filter { $0.showId == showId }
            .map(\.libraryFileName)
            .filter { TVLibraryStore.shared.item(id: $0) != nil }
            .prefix(Self.capturedCardLimit)
            .map { $0 }
    }

    static let capturedCardLimit = 40

    /// True while this capture is what the TV shows.
    func isCaptureOnProgram(_ id: String) -> Bool {
        let mgr = ExternalDisplayManager.shared
        guard !mgr.isCameraModeActive, let source = liveOutputSource else { return false }
        let url: URL
        switch source.content {
        case .image(let imageURL, _, _): url = imageURL
        case .video(let videoURL, _, _): url = videoURL
        default: return false
        }
        return url.lastPathComponent == id
            || url.deletingPathExtension().lastPathComponent == id
    }

    func configureCaptureCell(_ cell: CameraStillRibbonCell, id: String) {
        let item = TVLibraryStore.shared.item(id: id)
        let isVideo = item?.isVideo == true
        let live = isCaptureOnProgram(id)
        cell.configure(
            image: TVLibraryStore.shared.thumbnail(for: id),
            symbolName: isVideo ? "film" : "photo",
            isLive: live,
            accessibilityLabel: isVideo ? "Captured video" : "Captured photo",
            accessibilityHint: live
                ? "On the TV now."
                : (ExternalDisplayManager.shared.isCameraModeActive
                    ? "Puts it on the TV and closes the camera"
                    : "Puts it on the TV")
        )
    }

    /// Puts a capture on the TV through the Show, so its card there is the live
    /// one. While the camera holds the TV this ends the camera, and the screen
    /// closes (the first card, unlike this, keeps the camera open).
    func handleCaptureCardTap(_ id: String) {
        guard !isCaptureOnProgram(id), let show = onShowCapture else { return }
        Haptics.impactMedium()
        let mgr = ExternalDisplayManager.shared
        let cameraHeldTV = mgr.isCameraModeActive
        if cameraHeldTV { releaseCameraBeforeClosing() }
        show(id)
        if cameraHeldTV, mgr.isCameraModeActive, !isBeingDismissed {
            // Not shown at once (locked output, or the file is still downloading):
            // the camera keeps the TV, so take the picture back.
            isReleasingCamera = false
            updateLivePreviewSource(force: true)
            hideFreezeFrame()
        }
        refreshLiveChrome()
    }
}
