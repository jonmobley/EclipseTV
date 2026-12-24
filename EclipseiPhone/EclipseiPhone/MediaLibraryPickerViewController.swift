//
//  MediaLibraryPickerViewController.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// Page to pick library images, videos, or PDFs — either to Preview, or to add
/// into an open Show (multi-select + Add).
final class MediaLibraryPickerViewController: UIViewController {

    /// Filter chips for the library grid, in the Mac Library's order.
    enum Filter: Int, CaseIterable {
        case all
        case video
        case image
        case pdf
        /// Photos and recordings Eclipse's own camera took, newest first.
        case cameraRoll

        var title: String {
            switch self {
            case .all: return "All"
            case .image: return "Image"
            case .video: return "Video"
            case .pdf: return "PDF"
            case .cameraRoll: return "Camera Roll"
            }
        }
    }

    enum Item: Hashable {
        case media(String)
        case pdf(UUID)

        /// Show membership id (`LibraryItemDTO.id` or PDF uuid string).
        var membershipId: String {
            switch self {
            case .media(let id): return id
            case .pdf(let id): return id.uuidString
            }
        }
    }

    /// When set, taps toggle selection and **Add** appends to this Show (no live).
    var targetShowId: UUID?
    /// iPad: where the Home / Show / Library tabs stood when Library was opened.
    /// With `onSelectHeaderDestination` set, the page shows those tabs (Library
    /// selected) in place of Back, so Library reads as a tab and not a pushed page.
    var headerSelection: HomeHeaderNavSelection?
    /// Called after the page has closed because Home or Show was tapped.
    var onSelectHeaderDestination: ((HomeHeaderDestination) -> Void)?
    private lazy var headerTabs: HomeHeaderNavTabs = {
        let tabs = HomeHeaderNavTabs()
        tabs.onSelect = { [weak self] destination in
            guard let self, destination != .library else { return }
            // Hold the handler itself: the page can be gone by the time an animated
            // close finishes, and Home / Show must still act (same as `commitAddToShow`).
            let handler = self.onSelectHeaderDestination
            self.closePicker { handler?(destination) }
        }
        return tabs
    }()
    private lazy var headerTabsItem: UIBarButtonItem = {
        // The text tabs have no box of their own any more, so they get room
        // from the screen edge here: "Home" lines up with the page margin.
        let inset = UIView()
        headerTabs.translatesAutoresizingMaskIntoConstraints = false
        inset.addSubview(headerTabs)
        NSLayoutConstraint.activate([
            headerTabs.leadingAnchor.constraint(equalTo: inset.leadingAnchor, constant: 8),
            headerTabs.trailingAnchor.constraint(equalTo: inset.trailingAnchor),
            headerTabs.topAnchor.constraint(equalTo: inset.topAnchor),
            headerTabs.bottomAnchor.constraint(equalTo: inset.bottomAnchor),
        ])
        let item = UIBarButtonItem(customView: inset)
        if #available(iOS 26.0, *) { item.hidesSharedBackground = true }
        return item
    }()
    /// True for the Library page of the home pager: the Home header and its text
    /// tabs stand above it, so it has no Back, no title and no bar of its own.
    var isHomeTabPage = false
    /// Room under the last row for the home screen's floating music card, so no
    /// tile stays hidden under it (Library tab page only; 0 when no card shows).
    var miniPlayerBottomInset: CGFloat = 0 {
        didSet {
            guard miniPlayerBottomInset != oldValue else { return }
            applyMiniPlayerBottomInset()
        }
    }

    func applyMiniPlayerBottomInset() {
        guard let collectionView else { return }
        collectionView.contentInset.bottom = miniPlayerBottomInset
        collectionView.verticalScrollIndicatorInsets.bottom = miniPlayerBottomInset
    }
    /// Home pager page: filters by the home screen's search field (in the header).
    func setHomeTabSearchQuery(_ query: String) {
        guard query != searchQuery else { return }
        searchQuery = query
        if isViewLoaded { reload() }
    }
    /// Called when the user confirms Add in Show mode.
    var onAddToShow: (([String], [UUID]) -> Void)?
    /// Crop a video, or Custom framing for a still (same flow as Screen Fit).
    var onRequestEdit: ((String) -> Void)?
    /// Cut a video's start and end.
    var onRequestTrim: ((String) -> Void)?
    /// Replace a video’s poster frame.
    var onRequestVideoThumbnail: ((String) -> Void)?
    /// Persist Fit / Fill and sync to EclipseTV when linked.
    var onApplyScreenFit: ((LibraryItemDTO, MediaFitMode) -> Void)?
    /// Persist loop / mute and sync to EclipseTV when linked.
    var onApplyVideoSetting: ((String, Bool?, Bool?) -> Void)?
    /// A video's "When Video Ends" choice changed in a row menu.
    var onApplyVideoEndAction: ((String, VideoEndAction) -> Void)?
    /// Deletes after the picker’s confirmation. Grid owns TV + local teardown.
    var onPerformDelete: ((String) -> Void)?
    /// Re-send a purged Apple TV item from Photos.
    var onRequestResend: ((String) -> Void)?
    /// True when EclipseTV is linked; picks the delete message (unlinked, the
    /// Apple TV's copy is deleted the next time it links).
    var onIsEclipseTVLinked: (() -> Bool)?

    var filter: Filter = .all
    /// Order of the grid (Sort button beside the filters), remembered on this phone.
    var sort = LibrarySort.stored()
    /// When each photo / video file arrived on this phone, read once per id.
    private var addedDates: [String: Date?] = [:]
    private let sortButton = UIButton(type: .system)
    /// Home pager page only: the header shows Sort beside its "+" (2026-12-22, to
    /// give the filter row the full width), so this page hands it the menu.
    /// Called with the menu and the current choice's name whenever either changes.
    var onSortMenuChange: ((UIMenu, String) -> Void)? {
        didSet { onSortMenuChange?(makeSortMenu(), sort.title) }
    }
    var items: [Item] = []
    /// When each camera capture in the Library was taken, by Library id. Rebuilt on
    /// every reload; drives the Camera Roll filter and the tiles' camera mark.
    var captureDates: [String: Date] = [:]
    var searchQuery = ""
    var selected = Set<Item>()
    /// Multi-select from a tile's ⋯ › Select… (browsing only, not adding to a Show).
    var isSelecting = false
    /// Home pager page only: the header draws Done and Actions for this page.
    var onSelectingChanged: ((Bool, UIMenu?) -> Void)?
    /// Item ids already on `targetShowId` (media id or PDF uuid string).
    var memberIds: Set<String> = []
    var collectionView: UICollectionView!
    private let filterControl = UISegmentedControl(items: Filter.allCases.map(\.title))
    let emptyLabel = UILabel()
    private var thumbRetryWork: DispatchWorkItem?
    var addButton: UIBarButtonItem?
    /// Add to Library (Photos & Videos, PDF). Shown where no Home header
    /// "+" covers this page: the iPad Library destination, or Home's Media Library.
    var libraryAddMenu: UIMenu? {
        didSet { if isViewLoaded { updateRightBarButtons(searchActive: navigationItem.searchController != nil) } }
    }
    lazy var libraryAddButton: UIBarButtonItem = {
        let item = UIBarButtonItem(systemItem: .add, menu: libraryAddMenu)
        item.accessibilityLabel = "Add to Library"
        return item
    }()
    /// The page's own "+" shows: not under the Home header's, and not while
    /// picking for a Show (its Add would sit beside it), except on the iPad
    /// destination tabs, where this page stands in for the Library tab.
    var showsLibraryAddButton: Bool {
        libraryAddMenu != nil && !isHomeTabPage
            && (!isAddToShowMode || usesInstantTransition)
    }
    let searchBarButton: UIBarButtonItem = {
        let item = UIBarButtonItem(
            image: UIImage(systemName: "magnifyingglass"),
            style: .plain,
            target: nil,
            action: nil
        )
        item.accessibilityLabel = "Search"
        return item
    }()
    var searchController: UISearchController?

    var isAddToShowMode: Bool { targetShowId != nil }

    /// iPad destination tabs open and close this page with no slide animation.
    var usesInstantTransition = false

    private var isNavRoot: Bool {
        navigationController?.viewControllers.first === self
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        title = "Media Library"
        searchBarButton.target = self
        searchBarButton.action = #selector(searchTapped)
        if isAddToShowMode {
            let add = UIBarButtonItem(
                title: "Add",
                style: .done,
                target: self,
                action: #selector(addTapped)
            )
            add.isEnabled = false
            addButton = add
        }
        updateRightBarButtons(searchActive: false)
        registerForTraitChanges(
            [UITraitHorizontalSizeClass.self, UITraitVerticalSizeClass.self]
        ) { (controller: Self, _: UITraitCollection) in
            controller.refreshLeadingBarItem()
        }

        filterControl.selectedSegmentIndex = Filter.all.rawValue
        // "Camera Roll" is longer than the other names; equal widths would clip it.
        filterControl.apportionsSegmentWidthsByContent = true
        filterControl.addTarget(self, action: #selector(filterChanged), for: .valueChanged)
        filterControl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(filterControl)

        var sortConfig = UIButton.Configuration.plain()
        sortConfig.image = UIImage(systemName: "arrow.up.arrow.down")
        sortConfig.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(
            pointSize: 15, weight: .semibold
        )
        sortConfig.baseForegroundColor = .secondaryLabel
        sortButton.configuration = sortConfig
        sortButton.accessibilityLabel = "Sort"
        sortButton.showsMenuAsPrimaryAction = true
        sortButton.translatesAutoresizingMaskIntoConstraints = false
        // On the home pager Sort lives in the header beside "+".
        if !isHomeTabPage { view.addSubview(sortButton) }
        refreshSortButton()

        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 12
        layout.minimumLineSpacing = 12
        layout.sectionInset = UIEdgeInsets(top: 12, left: 16, bottom: 16, right: 16)

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .systemBackground
        collectionView.delegate = self
        collectionView.dataSource = self
        collectionView.allowsMultipleSelection = isAddToShowMode
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.register(
            LibraryThumbnailCell.self,
            forCellWithReuseIdentifier: LibraryThumbnailCell.reuseIdentifier
        )
        view.addSubview(collectionView)
        applyMiniPlayerBottomInset()

        emptyLabel.text = "No items"
        emptyLabel.textColor = .secondaryLabel
        emptyLabel.textAlignment = .center
        emptyLabel.font = .preferredFont(forTextStyle: .body)
        emptyLabel.numberOfLines = 0
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        emptyLabel.isHidden = true
        view.addSubview(emptyLabel)

        if isHomeTabPage {
            NSLayoutConstraint.activate([
                // With Sort up in the header the filters span the whole row.
                filterControl.trailingAnchor.constraint(
                    equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16
                )
            ])
        } else {
            NSLayoutConstraint.activate([
                filterControl.trailingAnchor.constraint(
                    equalTo: sortButton.leadingAnchor, constant: -4
                ),
                sortButton.trailingAnchor.constraint(
                    equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -8
                ),
                sortButton.centerYAnchor.constraint(equalTo: filterControl.centerYAnchor),
                sortButton.widthAnchor.constraint(equalToConstant: 44),
                sortButton.heightAnchor.constraint(equalToConstant: 44)
            ])
        }
        NSLayoutConstraint.activate([
            // Safe area, not the view: in landscape the view runs under the notch.
            // The extra top gap clears the glass bar buttons, which hang below a
            // landscape navigation bar.
            filterControl.topAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12
            ),
            filterControl.leadingAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16
            ),

            collectionView.topAnchor.constraint(
                equalTo: filterControl.bottomAnchor, constant: 8
            ),
            collectionView.leadingAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.leadingAnchor
            ),
            collectionView.trailingAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.trailingAnchor
            ),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: collectionView.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: collectionView.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(
                greaterThanOrEqualTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 32
            ),
            emptyLabel.trailingAnchor.constraint(
                lessThanOrEqualTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -32
            )
        ])

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(reload),
            name: PDFStore.didChangeNotification,
            object: nil
        )
        // Hide / show tiles whose delete waits on Undo.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(reload),
            name: PendingDeletes.didChangeNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(reload),
            name: PDFThumbnailStore.didChangeNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(reload),
            name: ExternalOutputSettings.didChangeNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(reload),
            name: MediaTitleStore.didChangeNotification,
            object: nil
        )
        // Thumbs load from disk in the background, often after the one-off retry
        // reload below, so fill each tile in as its thumb arrives.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(mediaThumbnailDidChange(_:)),
            name: TVLibraryStore.thumbnailDidChangeNotification,
            object: nil
        )
        // iCloud downloads flip tiles from "In iCloud" to "Downloading…" to playable.
        for name in [ImportedMediaStore.didChangeNotification, CaptureStore.didChangeNotification] {
            NotificationCenter.default.addObserver(
                self, selector: #selector(cloudMediaDidChange), name: name, object: nil
            )
        }
        reload()
    }

    /// Paints the picture that just arrived onto its tile.
    ///
    /// Uses the picture carried by the notice, not a read-back from the store's
    /// purgeable cache, which may already have dropped it in a big library. A tile
    /// UIKit has made but not yet put on screen has no `cellForItem` here; it is
    /// filled in `willDisplay` instead.
    @objc func mediaThumbnailDidChange(_ note: Notification) {
        guard let id = note.userInfo?[TVLibraryStore.thumbnailIdKey] as? String,
              let index = items.firstIndex(of: .media(id))
        else { return }
        let indexPath = IndexPath(item: index, section: 0)
        guard let cell = collectionView.cellForItem(at: indexPath) as? LibraryThumbnailCell
        else { return }
        let image = note.userInfo?[TVLibraryStore.thumbnailImageKey] as? UIImage
        // No picture means loading gave up: redraw so the tile can say why.
        guard image == nil || cell.isShowingPlaceholder else { return }
        configureTile(cell, at: indexPath, mediaThumbnail: image)
    }

    deinit {
        thumbRetryWork?.cancel()
        NotificationCenter.default.removeObserver(self)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if !isHomeTabPage {
            navigationController?.setNavigationBarHidden(false, animated: animated)
        }
        refreshLeadingBarItem()
    }

    /// Tabs on a full iPad canvas, Back everywhere else (iPhone, narrow iPad windows).
    private func refreshLeadingBarItem() {
        if isHomeTabPage {
            navigationItem.hidesBackButton = true
            navigationItem.leftBarButtonItem = nil
            // The Library tab names the page; `title` stays for VoiceOver.
            navigationItem.titleView = UIView()
            return
        }
        let showsTabs = onSelectHeaderDestination != nil
            && HomeHeaderNavLayout.showsDestinationTabs(
                horizontalSizeClass: traitCollection.horizontalSizeClass,
                verticalSizeClass: traitCollection.verticalSizeClass
            )
        if showsTabs {
            var selection = headerSelection ?? .home
            selection.isLibrary = true
            headerTabs.apply(selection)
            navigationItem.hidesBackButton = true
            navigationItem.leftBarButtonItem = headerTabsItem
            // The selected tab names the page; `title` stays for VoiceOver.
            navigationItem.titleView = UIView()
        } else {
            navigationItem.hidesBackButton = false
            navigationItem.titleView = nil
            navigationItem.leftBarButtonItem = isNavRoot
                ? UIBarButtonItem(
                    title: "Back",
                    style: .plain,
                    target: self,
                    action: #selector(backTapped)
                )
                : nil
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let layout = collectionView.collectionViewLayout
                as? UICollectionViewFlowLayout else { return }
        let inset = layout.sectionInset.left
        let spacing = layout.minimumInteritemSpacing
        let orientation = ExternalOutputSettings.orientation
        let columns = CGFloat(orientation.gridColumnCount(
            forWidth: collectionView.bounds.width,
            sectionInset: inset,
            spacing: spacing
        ))
        let totalSpacing = inset * 2 + spacing * (columns - 1)
        let side = max(
            ((collectionView.bounds.width - totalSpacing) / columns).rounded(.down),
            1
        )
        let aspect = orientation.gridCellHeightOverWidth
        // Each card's name sits on a line under its picture.
        layout.itemSize = CGSize(
            width: side,
            height: side * aspect + LibraryThumbnailCell.nameLineHeight
        )
    }

    // MARK: - Actions

    @objc private func backTapped() {
        closePicker()
    }

    /// Pops when pushed from Home; dismisses when this page is the presented root.
    private func closePicker(completion: (() -> Void)? = nil) {
        let animated = !usesInstantTransition
        if let nav = navigationController, nav.viewControllers.first !== self {
            nav.popViewController(animated: animated)
            if let completion {
                if let coordinator = nav.transitionCoordinator {
                    coordinator.animate(alongsideTransition: nil) { _ in
                        completion()
                    }
                } else {
                    completion()
                }
            }
            return
        }
        dismiss(animated: animated, completion: completion)
    }

    @objc private func addTapped() {
        guard isAddToShowMode, !selected.isEmpty else { return }
        let selectedIds = selected.map(\.membershipId)
        if AlreadyInShowAlert.needsConfirmation(
            selectedIds: selectedIds,
            memberIds: memberIds
        ) {
            AlreadyInShowAlert.present(from: self) { [weak self] in
                self?.commitAddToShow()
            }
            return
        }
        commitAddToShow()
    }

    private func commitAddToShow() {
        var mediaIds: [String] = []
        var pdfIds: [UUID] = []
        for item in selected {
            switch item {
            case .media(let id): mediaIds.append(id)
            case .pdf(let id): pdfIds.append(id)
            }
        }
        let add = onAddToShow
        closePicker {
            add?(mediaIds, pdfIds)
        }
    }

    @objc private func filterChanged() {
        filter = Filter(rawValue: filterControl.selectedSegmentIndex) ?? .all
        selected.removeAll()
        updateAddButton()
        reload()
    }

    private func updateAddButton() {
        addButton?.isEnabled = !selected.isEmpty
        let count = selected.count
        addButton?.title = count > 0 ? "Add (\(count))" : "Add"
    }

    /// Toggles a tile in the Add-to-Show selection. Members stay selectable.
    private func toggleAddSelection(for item: Item, at indexPath: IndexPath) {
        if selected.contains(item) {
            selected.remove(item)
        } else {
            selected.insert(item)
        }
        updateAddButton()
        guard let cell = collectionView.cellForItem(at: indexPath)
                as? LibraryThumbnailCell else { return }
        let isSelected = selected.contains(item)
        cell.setPickerSelected(isSelected)
        cell.accessibilityTraits = isSelected ? [.selected] : []
    }

    // MARK: - Data

    /// Brings the library's availability up to date before redrawing, so a tile
    /// never reads a stale "In iCloud" after its download finished.
    @objc private func cloudMediaDidChange() {
        TVLibraryStore.shared.refreshMergedImports()
        TVLibraryStore.shared.refreshMergedCaptures()
        reload()
    }

    @objc func reload() {
        let hidden = PendingDeletes.shared.hiddenLibraryIds
        let media = TVLibraryStore.shared.items.filter { !hidden.contains($0.id) }
        let pdfs = PDFStore.shared.documents.filter { !hidden.contains($0.id.uuidString) }
        memberIds = {
            guard let showId = targetShowId,
                  let album = LocalAlbumStore.shared.album(id: showId)
            else { return [] }
            return Set(album.itemIds)
        }()
        captureDates = LibraryCameraRoll.captureDates()
        items = displayedItems(from: media, pdfs: pdfs)
        selected = selected.filter { items.contains($0) }
        emptyLabel.isHidden = !items.isEmpty
        emptyLabel.text = emptyMessage()
        collectionView.reloadData()
        updateAddButton()
        if isSelecting { selectionDidChange() }
        scheduleThumbnailRetry()
    }

    /// The Sort menu, with a check on the current choice, and its spoken value.
    private func refreshSortButton() {
        let menu = makeSortMenu()
        sortButton.menu = menu
        sortButton.accessibilityValue = sort.title
        onSortMenuChange?(menu, sort.title)
    }

    /// The Sort menu, with a check on the current choice.
    func makeSortMenu() -> UIMenu {
        UIMenu(
            title: "Sort",
            children: LibrarySort.allCases.map { choice in
                UIAction(title: choice.title, state: choice == sort ? .on : .off) {
                    [weak self] _ in
                    self?.applySort(choice)
                }
            }
        )
    }

    private func applySort(_ choice: LibrarySort) {
        guard choice != sort else { return }
        sort = choice
        LibrarySort.store(choice)
        refreshSortButton()
        reload()
        if !items.isEmpty {
            collectionView.setContentOffset(
                CGPoint(x: 0, y: -collectionView.adjustedContentInset.top), animated: false
            )
        }
    }

    /// When the photo / video file for `id` arrived on this phone (its file's creation
    /// date); nil when the file is not here, e.g. it lives only on the Apple TV.
    private func addedDate(forMediaId id: String) -> Date? {
        if let known = addedDates[id] { return known }
        let date = LocalMediaStore.shared.localURL(forId: id).flatMap {
            (try? FileManager.default.attributesOfItem(atPath: $0.path))?[.creationDate] as? Date
        }
        addedDates[id] = .some(date)
        return date
    }

    /// Type filter, then title / filename search, then the chosen sort.
    func displayedItems(from media: [LibraryItemDTO], pdfs: [SavedPDF]) -> [Item] {
        let listed = filteredItems(from: media, pdfs: pdfs)
        guard sort != .standard else { return listed }
        let pdfById = Dictionary(pdfs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let needsDates = sort == .recentlyAdded
        return sort.sorted(listed.map { item in
            switch item {
            case .media(let id):
                return LibrarySort.Entry(
                    value: item,
                    title: MediaTitleStore.title(forId: id),
                    addedAt: needsDates ? addedDate(forMediaId: id) : nil
                )
            case .pdf(let id):
                return LibrarySort.Entry(
                    value: item, title: pdfById[id]?.title, addedAt: pdfById[id]?.createdAt
                )
            }
        })
    }

    private func filteredItems(from media: [LibraryItemDTO], pdfs: [SavedPDF]) -> [Item] {
        let mediaItems = media.map { Item.media($0.id) }
        let pdfItems = pdfs.map { Item.pdf($0.id) }
        let typed: [Item]
        switch filter {
        case .all:
            typed = mediaItems + pdfItems
        case .image:
            typed = media.filter { !$0.isVideo }.map { .media($0.id) }
        case .video:
            typed = media.filter(\.isVideo).map { .media($0.id) }
        case .pdf:
            typed = pdfItems
        case .cameraRoll:
            typed = LibraryCameraRoll.items(in: media, captureDates: captureDates)
                .map { .media($0.id) }
        }
        return typed.filter { itemMatchesSearch($0, media: media, pdfs: pdfs) }
    }

    /// Overlay title, filename, or PDF title.
    func itemMatchesSearch(
        _ item: Item,
        media: [LibraryItemDTO],
        pdfs: [SavedPDF]
    ) -> Bool {
        switch item {
        case .media(let id):
            let name = media.first(where: { $0.id == id })?.name
            return LibrarySearch.matches(
                searchQuery,
                in: [MediaTitleStore.title(forId: id), name]
            )
        case .pdf(let id):
            let title = pdfs.first(where: { $0.id == id })?.title
            return LibrarySearch.matches(searchQuery, in: [title])
        }
    }

    /// Why a tile has no picture, once loading has given up: the file is only on the
    /// Apple TV, or it is gone. Nil while a picture may still arrive, and for iCloud
    /// rows, which already say "In iCloud".
    func missingPictureNote(for item: LibraryItemDTO) -> String? {
        guard item.isAvailable != false,
              TVLibraryStore.shared.thumbnailLoadFailed(for: item.id),
              LocalMediaStore.shared.localURL(forId: item.id) == nil
        else { return nil }
        return TVLibraryStore.shared.isListedByAppleTV(item.id) ? "On Apple TV" : "File Missing"
    }

    /// Reloads once after disk thumbnails may have arrived (store uses a sole delegate).
    private func scheduleThumbnailRetry() {
        thumbRetryWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.collectionView.reloadData()
        }
        thumbRetryWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
    }

    /// Empty copy; search misses vs Display Mode bucket.
    func emptyMessage() -> String {
        let needle = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if !needle.isEmpty {
            return "No titles matching “\(needle)”"
        }
        let mode = ExternalOutputSettings.orientation.rawValue
        if filter == .cameraRoll {
            return "Nothing in Camera Roll for \(mode).\n"
                + "Photos and recordings you take with the camera appear here."
        }
        guard TVLibraryStore.shared.inactiveModeHasContent() else {
            return "No items in \(mode)"
        }
        let other = ExternalOutputSettings.isVerticalMode ? "Landscape" : "Vertical"
        return "No items in \(mode).\nSwitch Display Mode to see \(other) media."
    }
}

// MARK: - UICollectionViewDataSource

extension MediaLibraryPickerViewController: UICollectionViewDataSource {
    func collectionView(
        _ collectionView: UICollectionView,
        numberOfItemsInSection section: Int
    ) -> Int {
        items.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: LibraryThumbnailCell.reuseIdentifier,
            for: indexPath
        ) as? LibraryThumbnailCell else {
            return UICollectionViewCell()
        }
        configureTile(cell, at: indexPath)
        return cell
    }
}

extension MediaLibraryPickerViewController {
    /// Draws the tile at `indexPath`.
    /// - Parameter mediaThumbnail: A picture already in hand for a media tile;
    ///   nil reads the store (and starts a load when it has none yet).
    func configureTile(
        _ cell: LibraryThumbnailCell,
        at indexPath: IndexPath,
        mediaThumbnail: UIImage? = nil
    ) {
        cell.namesBelow = true
        guard items.indices.contains(indexPath.item) else { return }
        let item = items[indexPath.item]
        switch item {
        case .media(let id):
            if let libraryItem = TVLibraryStore.shared.items.first(where: { $0.id == id }) {
                let thumbnail = mediaThumbnail ?? TVLibraryStore.shared.thumbnail(for: id)
                // Keeps this tile's picture through a memory purge while it is on screen.
                TVLibraryStore.shared.pinVisibleThumbnailId(id)
                cell.configure(with: libraryItem, thumbnail: thumbnail, isLive: false)
                if thumbnail == nil, let note = missingPictureNote(for: libraryItem) {
                    cell.setMissingPictureNote(note)
                }
                // In Camera Roll every tile is a capture, so the mark says nothing.
                cell.setCameraRollMark(filter != .cameraRoll && captureDates[id] != nil)
                if !isAddToShowMode {
                    cell.setMoreMenu(mediaLibraryMenu(for: libraryItem))
                }
            }
        case .pdf(let id):
            if let doc = PDFStore.shared.documents.first(where: { $0.id == id }) {
                cell.configureSpecial(
                    title: doc.title,
                    systemImage: ThumbnailTypeIcon.pdf.systemName,
                    thumbnail: PDFThumbnailStore.shared.image(for: id),
                    fillColor: .darkGray,
                    isLive: false,
                    titleNumberOfLines: 1,
                    typeIcon: .pdf
                )
                if !isAddToShowMode {
                    cell.setMoreMenu(pdfLibraryMenu(for: doc))
                }
            }
        }
        applySelectionAppearance(to: cell, item: item)
    }
}

// MARK: - UICollectionViewDelegate

extension MediaLibraryPickerViewController: UICollectionViewDelegate {
    /// UIKit makes tiles a moment before they scroll in. A picture that landed in
    /// that gap found no tile on screen, so a tile still blank here is filled now
    /// (or its load is started again if the cache has let the picture go).
    func collectionView(
        _ collectionView: UICollectionView,
        willDisplay cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        guard let cell = cell as? LibraryThumbnailCell, cell.isShowingPlaceholder,
              items.indices.contains(indexPath.item),
              case .media(let id) = items[indexPath.item],
              let image = TVLibraryStore.shared.thumbnail(for: id)
        else { return }
        configureTile(cell, at: indexPath, mediaThumbnail: image)
    }

    func collectionView(
        _ collectionView: UICollectionView,
        didSelectItemAt indexPath: IndexPath
    ) {
        guard items.indices.contains(indexPath.item) else { return }
        let item = items[indexPath.item]
        if isAddToShowMode {
            collectionView.deselectItem(at: indexPath, animated: false)
            toggleAddSelection(for: item, at: indexPath)
            return
        }
        if isSelecting {
            collectionView.deselectItem(at: indexPath, animated: false)
            toggleSelection(for: item, at: indexPath)
            return
        }
        switch item {
        case .media(let id):
            guard let libraryItem = TVLibraryStore.shared.items.first(where: { $0.id == id })
            else { return }
            previewMedia(libraryItem)
        case .pdf(let id):
            guard let doc = PDFStore.shared.documents.first(where: { $0.id == id }) else {
                return
            }
            previewPDF(doc)
        }
    }

    func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfigurationForItemAt indexPath: IndexPath,
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard !isAddToShowMode, !isSelecting,
              items.indices.contains(indexPath.item) else { return nil }
        let item = items[indexPath.item]
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) {
            [weak self] _ in
            self?.libraryContextMenu(for: item)
        }
    }
}
