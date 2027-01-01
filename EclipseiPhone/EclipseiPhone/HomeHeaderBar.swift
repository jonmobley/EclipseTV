//
//  HomeHeaderBar.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// Top header for the home screen.
///
/// Compact: page dropdown · + New Show (Home) or Lock / Blackout / Settings / +
/// (Show). Regular-width and -height iPad replaces the dropdown with Home, Show,
/// and Library tabs; Home tab returns from Show, so the back chevron is
/// hidden. Compact Split View and iPhone keep the dropdown.
/// iCloud Sync status surfaces via `EclipseSyncStatusBanner`, not the header.
final class HomeHeaderBar: UIView {

    // MARK: - Subviews

    private let backButton = MinimumHitTargetButton(type: .system)
    private let leadingNavStack = UIStackView()
    private let menuPill = UIView()
    private let libraryButton = MinimumHitTargetButton(type: .system)
    private let navTabs = HomeHeaderNavTabs()
    /// The 52pt row of controls. The text tabs sit under it on an upright phone.
    private let rowGuide = UILayoutGuide()
    /// Home · Library · Show · Music, when the home screen pages (compact width).
    let tabStrip = HomeTabStripView()
    /// Fills the status-bar area above the bar so nothing scrolls through it.
    private let topBackdrop = UIView()
    private let searchButton = MinimumHitTargetButton(type: .system)
    /// Full iPad canvas: the same search, left of the Home / Show / Library tabs.
    private let canvasSearchButton = MinimumHitTargetButton(type: .system)
    /// The search field and Cancel, under the tabs while a page is being searched.
    private let searchRow = UIView()
    let searchField = UISearchTextField()
    private let cancelSearchButton = UIButton(type: .system)
    private let addMusicButton = MinimumHitTargetButton(type: .system)
    /// Library page "+": imports photos, videos and PDFs into the Library only.
    private let addLibraryButton = MinimumHitTargetButton(type: .system)
    /// Library page's Sort, left of its "+" (moved up from the filter row, 2026-12-22).
    private let sortLibraryButton = MinimumHitTargetButton(type: .system)
    private let trailingStack = UIStackView()
    /// Turns while iCloud content is arriving: at the end of the tab row on an
    /// upright phone (beside the name it squeezed the name away), else left of
    /// the trailing buttons.
    private let syncSpinner = SyncSpinnerView()
    /// Saves the audience picture as a new card; left of Lock, set apart by a gap.
    private let screenshotButton = MinimumHitTargetButton(type: .system)
    private let lockButton = MinimumHitTargetButton(type: .system)
    private let freezeButton = MinimumHitTargetButton(type: .system)
    private let blackButton = MinimumHitTargetButton(type: .system)
    private let settingsButton = MinimumHitTargetButton(type: .system)
    private let addButton = MinimumHitTargetButton(type: .system)
    private let newShowButton = MinimumHitTargetButton(type: .system)
    private let doneButton = ArrangeDoneButton()
    private let selectActionsButton = MinimumHitTargetButton(type: .system)

    /// Screenshot, Lock, Freeze and Blackout on an iPhone: a row of their own
    /// that the Show page places above the preview (owner's call 2026-12-25).
    /// Nil on iPad, where they stay beside "+".
    private(set) var liveControlsRow: LiveControlsRowView?

    /// The "+" was tapped.
    var onAdd: (() -> Void)?
    /// Invoked when the Settings control is tapped.
    var onOpenSettings: (() -> Void)?
    /// Invoked when Show-mode back returns to Home.
    var onGoBack: (() -> Void)?
    /// Invoked when the live-output Lock control is tapped.
    var onToggleLiveLock: (() -> Void)?
    /// Invoked when the Blackout control is tapped.
    var onPresentBlack: (() -> Void)?
    /// Header snowflake: hold the audience screen still.
    var onToggleFreeze: (() -> Void)?
    /// Header camera: save what the audience sees as a new card.
    var onTakeScreenshot: (() -> Void)?
    /// Blackout's long-press menu: Black or White.
    var onSelectBlankKind: ((OutputBlankKind) -> Void)?
    /// Invoked when New Show is tapped on Home.
    var onNewShow: (() -> Void)?
    /// Invoked when Done is tapped while arranging tiles.
    var onDoneArranging: (() -> Void)?
    /// Invoked when Done is tapped while multi-selecting tiles.
    var onDoneSelecting: (() -> Void)?
    /// Invoked by an iPad destination tab (Home, Show, Library, Music).
    var onSelectDestination: ((HomeHeaderDestination) -> Void)?
    /// Invoked when a text tab is tapped (compact width).
    var onSelectTab: ((HomeTab) -> Void)?
    /// Invoked by "Camera" on the tab row.
    /// Arranging, selecting or searching started or stopped (the Camera button
    /// steps aside meanwhile).
    var onOverlayStateChange: (() -> Void)?
    /// Invoked by the Search control (Library, Show and Music pages).
    var onBeginSearch: (() -> Void)?
    /// Invoked as the search text changes.
    var onSearchTextChanged: ((String) -> Void)?
    /// Invoked by Cancel beside the search field.
    var onCancelSearch: (() -> Void)?

    /// Height of the row of controls, without the text tabs.
    static let rowHeight: CGFloat = 52
    /// Search button's left edge. Its 36-point tap area is wider than the glass
    /// drawn in it; this sets the glass just inside the 16-point page margin,
    /// where its round shape reads as level with the cards' edge.
    static let searchButtonLeading: CGFloat = 9
    /// Tap area to the tabs. Shrinks as `searchButtonLeading` grows, so the
    /// tabs stay where they are.
    static let searchToTabsGap: CGFloat = 11
    /// How far below the row's centre the glass sits: centred on the tab
    /// words' lowercase letters, not on their full line height.
    static let searchButtonDrop: CGFloat = 1.5

    /// Bar height: the row alone, or the row plus the text tabs under it. In phone
    /// landscape the tabs sit inside the row, where height is short and width is not.
    /// Searching never changes it: the search field takes the tabs' place.
    static func height(
        showsTabStrip: Bool,
        verticalSizeClass: UIUserInterfaceSizeClass
    ) -> CGFloat {
        guard showsTabStrip else { return rowHeight }
        let tabs = verticalSizeClass == .compact ? 0 : HomeTabStripView.height
        return rowHeight + tabs
    }

    /// EclipseTV Multipeer link — read by output-status chrome.
    private(set) var connectionState: ConnectionDisplayState = .paused
    /// External/AirPlay display available — read by output-status chrome.
    private(set) var isAirPlayConnected = false
    private var isLiveLocked = false
    private var isBlackLive = false
    private var isFrozen = false
    private var compactLiveControls = false
    private var blankKind = OutputBlankKind.current
    private var showsShowChrome = false
    private var isArranging = false
    private var isSelecting = false
    /// Tiles are being arranged or selected.
    var isEditingTiles: Bool { isArranging || isSelecting }
    /// Page the pager is on; picks the trailing controls when the tabs show.
    private var tabPage: HomeTab = .home
    /// False while Music is inside a playlist, which has its own "+".
    private var musicAddAvailable = true
    /// The whole-app search page is in front: no trailing controls.
    private(set) var isOnSearchPage = false
    /// True while the search field is showing.
    private(set) var isSearching = false
    /// The tab row (search icon + text tabs, or the search field in their place)
    /// under the controls (upright) or inside that row (phone landscape).
    private var tabStripBelowConstraints: [NSLayoutConstraint] = []
    private var tabStripInlineConstraints: [NSLayoutConstraint] = []
    private var syncSpinnerInRowConstraints: [NSLayoutConstraint] = []
    private var searchRowCanvasConstraints: [NSLayoutConstraint] = []
    private var menuPillLeadingToBack: NSLayoutConstraint?
    private var menuPillLeadingToSafe: NSLayoutConstraint?

    // MARK: - Init

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupViews()
        setConnectionState(.paused)
        applyTrailingChrome()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Setup

    private func setupViews() {
        addLayoutGuide(rowGuide)
        topBackdrop.backgroundColor = .systemBackground
        topBackdrop.isUserInteractionEnabled = false
        topBackdrop.isHidden = true
        topBackdrop.translatesAutoresizingMaskIntoConstraints = false
        addSubview(topBackdrop)

        let symbol = UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        backButton.configuration = Self.barIconConfig(
            systemName: "chevron.left",
            symbolConfig: symbol
        )
        backButton.accessibilityLabel = "Back"
        backButton.accessibilityHint = "Returns to Home"
        backButton.isHidden = true
        backButton.addTarget(self, action: #selector(backTapped), for: .touchUpInside)
        backButton.translatesAutoresizingMaskIntoConstraints = false
        addSubview(backButton)

        menuPill.backgroundColor = .clear
        menuPill.layer.cornerRadius = 18
        menuPill.layer.cornerCurve = .continuous
        menuPill.layer.borderWidth = 1
        menuPill.layer.borderColor = UIColor.separator.cgColor
        menuPill.translatesAutoresizingMaskIntoConstraints = false
        navTabs.translatesAutoresizingMaskIntoConstraints = false
        navTabs.onSelect = { [weak self] destination in
            self?.onSelectDestination?(destination)
        }
        leadingNavStack.axis = .horizontal
        leadingNavStack.alignment = .center
        leadingNavStack.spacing = 0
        leadingNavStack.translatesAutoresizingMaskIntoConstraints = false
        leadingNavStack.addArrangedSubview(menuPill)
        leadingNavStack.addArrangedSubview(canvasSearchButton)
        leadingNavStack.setCustomSpacing(Self.searchToTabsGap, after: canvasSearchButton)
        leadingNavStack.addArrangedSubview(navTabs)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(syncActivityChanged),
            name: CloudSyncActivity.didChangeNotification,
            object: nil
        )
        addSubview(leadingNavStack)
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) {
            (view: Self, _: UITraitCollection) in
            view.menuPill.layer.borderColor = UIColor.separator.cgColor
            view.applyLockButtonAppearance()
            view.applyBlackButtonAppearance()
            view.applyNewShowButtonAppearance()
        }
        registerForTraitChanges([
            UITraitHorizontalSizeClass.self,
            UITraitVerticalSizeClass.self
        ]) { (view: Self, _: UITraitCollection) in
            view.applySizeClassChrome()
        }

        var libraryConfig = UIButton.Configuration.plain()
        libraryConfig.title = "Home"
        libraryConfig.image = UIImage(
            systemName: "chevron.down",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
        )
        libraryConfig.imagePlacement = .trailing
        libraryConfig.imagePadding = 4
        libraryConfig.baseForegroundColor = .label
        libraryConfig.contentInsets = NSDirectionalEdgeInsets(
            top: 6, leading: 12, bottom: 6, trailing: 10
        )
        libraryConfig.titleLineBreakMode = .byTruncatingTail
        libraryConfig.titleTextAttributesTransformer =
            UIConfigurationTextAttributesTransformer { incoming in
                var outgoing = incoming
                outgoing.font = .systemFont(ofSize: 17, weight: .semibold)
                return outgoing
            }
        libraryButton.configuration = libraryConfig
        libraryButton.showsMenuAsPrimaryAction = true
        libraryButton.accessibilityLabel = "Home menu"
        libraryButton.accessibilityHint =
            "Open Show, New Show, Camera Mode, Settings, and Recent Shows"
        libraryButton.translatesAutoresizingMaskIntoConstraints = false
        libraryButton.setContentCompressionResistancePriority(
            .defaultLow, for: .horizontal
        )
        leadingNavStack.setContentCompressionResistancePriority(
            .defaultLow, for: .horizontal
        )
        navTabs.setContentCompressionResistancePriority(
            .defaultLow, for: .horizontal
        )
        menuPill.addSubview(libraryButton)

        // The Mac's outline camera and word (`LiveScreenshot`). It changes
        // nothing on the audience screen, so it never lights up.
        var screenshotConfig = Self.barIconConfig(
            systemName: LiveScreenshot.systemImage,
            symbolConfig: UIImage.SymbolConfiguration(pointSize: 20, weight: .regular)
        )
        // The frame corners are heavy at the top, so the glyph reads high next
        // to Lock / Freeze / Blackout even when its box is level; 1 pt lower
        // looks level (owner's note, 2026-12-22).
        screenshotConfig.contentInsets = NSDirectionalEdgeInsets(
            top: 7, leading: 6, bottom: 5, trailing: 6
        )
        screenshotButton.configuration = liveControl(screenshotConfig, title: LiveScreenshot.title)
        screenshotButton.translatesAutoresizingMaskIntoConstraints = false
        screenshotButton.accessibilityLabel = LiveScreenshot.title
        screenshotButton.accessibilityHint =
            "Saves what the audience is seeing as a new photo card in this Show"
        screenshotButton.accessibilityIdentifier = "home.screenshot.button"
        screenshotButton.addAction(UIAction { [weak self] _ in
            self?.onTakeScreenshot?()
        }, for: .touchUpInside)

        lockButton.translatesAutoresizingMaskIntoConstraints = false
        lockButton.accessibilityLabel = "Lock live output"
        lockButton.accessibilityHint =
            "When on, the current live output stays fixed; media, Screensaver, and Background open in Preview"
        lockButton.addTarget(self, action: #selector(lockTapped), for: .touchUpInside)
        applyLockButtonAppearance()

        blackButton.translatesAutoresizingMaskIntoConstraints = false
        blackButton.accessibilityHint =
            "Toggles a black or white screen on the live output — AirPlay, Apple TV, "
            + "or the preview on this iPhone. Touch and hold to choose Black or White."
        blackButton.addTarget(self, action: #selector(blackTapped), for: .touchUpInside)
        // Long press picks Black or White; a tap still toggles Blackout.
        blackButton.showsMenuAsPrimaryAction = false
        applyBlackButtonAppearance()

        freezeButton.translatesAutoresizingMaskIntoConstraints = false
        freezeButton.accessibilityLabel = "Freeze"
        freezeButton.accessibilityHint =
            "Holds the audience screen still; media, Screensaver, and Background open in Preview"
        freezeButton.addTarget(self, action: #selector(freezeTapped), for: .touchUpInside)
        applyFreezeButtonAppearance()

        // Plain SF Symbols, like UIBarButtonItem — not icons in stroked circles.
        let symbolConfig = UIImage.SymbolConfiguration(pointSize: 20, weight: .regular)
        settingsButton.configuration = Self.barIconConfig(
            systemName: "gearshape.fill",
            symbolConfig: symbolConfig
        )
        settingsButton.translatesAutoresizingMaskIntoConstraints = false
        settingsButton.accessibilityLabel = "Settings"
        settingsButton.accessibilityHint = "Open Settings; edit the open Show there"
        settingsButton.addTarget(self, action: #selector(settingsTapped), for: .touchUpInside)

        addButton.configuration = Self.barIconConfig(
            systemName: "plus",
            symbolConfig: symbolConfig,
            foreground: .accent
        )
        addButton.translatesAutoresizingMaskIntoConstraints = false
        addButton.accessibilityLabel = "Add"
        addButton.addAction(
            UIAction { [weak self] _ in self?.onAdd?() }, for: .primaryActionTriggered
        )

        // Sized and weighted like the tab words it sits beside, and as quiet as
        // a tab that is not current, so it reads as part of the row.
        searchButton.configuration = Self.barIconConfig(
            systemName: "magnifyingglass",
            symbolConfig: UIImage.SymbolConfiguration(
                font: HomeTabStripView.tabFont, scale: .medium
            ),
            foreground: .secondaryLabel
        )
        searchButton.translatesAutoresizingMaskIntoConstraints = false
        searchButton.accessibilityLabel = "Search"
        searchButton.accessibilityHint = "Searches Shows, Library and Music by name"
        searchButton.accessibilityIdentifier = "home.search.button"
        searchButton.isHidden = true
        // First on the tab row, left of Home (owner's call 2026-11-26).
        addSubview(searchButton)
        searchButton.addAction(UIAction { [weak self] _ in
            self?.onBeginSearch?()
        }, for: .touchUpInside)

        canvasSearchButton.configuration = Self.barIconConfig(
            systemName: "magnifyingglass",
            symbolConfig: UIImage.SymbolConfiguration(
                font: HomeTabStripView.tabFont, scale: .medium
            ),
            foreground: .secondaryLabel
        )
        canvasSearchButton.translatesAutoresizingMaskIntoConstraints = false
        canvasSearchButton.accessibilityLabel = "Search"
        canvasSearchButton.accessibilityHint = searchButton.accessibilityHint
        canvasSearchButton.accessibilityIdentifier = "home.search.canvasButton"
        canvasSearchButton.isHidden = true
        canvasSearchButton.addAction(UIAction { [weak self] _ in
            self?.onBeginSearch?()
        }, for: .touchUpInside)

        searchRow.isHidden = true
        searchRow.translatesAutoresizingMaskIntoConstraints = false
        addSubview(searchRow)
        searchField.translatesAutoresizingMaskIntoConstraints = false
        searchField.autocapitalizationType = .none
        searchField.autocorrectionType = .no
        searchField.returnKeyType = .search
        searchField.accessibilityIdentifier = "home.search.field"
        searchField.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.onSearchTextChanged?(self.searchField.text ?? "")
        }, for: .editingChanged)
        // Return keeps the results and puts the keyboard away.
        searchField.addAction(UIAction { [weak self] _ in
            self?.searchField.resignFirstResponder()
        }, for: .editingDidEndOnExit)
        searchRow.addSubview(searchField)
        cancelSearchButton.setTitle("Cancel", for: .normal)
        cancelSearchButton.titleLabel?.font = .systemFont(ofSize: 16, weight: .regular)
        cancelSearchButton.translatesAutoresizingMaskIntoConstraints = false
        cancelSearchButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        cancelSearchButton.setContentHuggingPriority(.required, for: .horizontal)
        cancelSearchButton.accessibilityLabel = "Cancel search"
        cancelSearchButton.addAction(UIAction { [weak self] _ in
            self?.onCancelSearch?()
        }, for: .touchUpInside)
        searchRow.addSubview(cancelSearchButton)

        addMusicButton.configuration = Self.barIconConfig(
            systemName: "plus",
            symbolConfig: symbolConfig,
            foreground: .accent
        )
        addMusicButton.translatesAutoresizingMaskIntoConstraints = false
        addMusicButton.accessibilityLabel = "Add Music"
        addMusicButton.accessibilityHint = "Adds music or makes a playlist"
        addMusicButton.isHidden = true
        addMusicButton.showsMenuAsPrimaryAction = true

        addLibraryButton.configuration = Self.barIconConfig(
            systemName: "plus",
            symbolConfig: symbolConfig,
            foreground: .accent
        )
        addLibraryButton.translatesAutoresizingMaskIntoConstraints = false
        addLibraryButton.accessibilityLabel = "Add to Library"
        addLibraryButton.accessibilityHint = "Adds photos, videos or PDFs to the Library"
        addLibraryButton.accessibilityIdentifier = "home.library.add"
        addLibraryButton.showsMenuAsPrimaryAction = true
        addLibraryButton.isHidden = true

        sortLibraryButton.configuration = Self.barIconConfig(
            systemName: "arrow.up.arrow.down",
            symbolConfig: symbolConfig,
            foreground: .label
        )
        sortLibraryButton.translatesAutoresizingMaskIntoConstraints = false
        sortLibraryButton.accessibilityLabel = "Sort"
        sortLibraryButton.accessibilityIdentifier = "home.library.sort"
        sortLibraryButton.showsMenuAsPrimaryAction = true
        sortLibraryButton.isHidden = true

        tabStrip.translatesAutoresizingMaskIntoConstraints = false
        tabStrip.isHidden = true
        tabStrip.onSelect = { [weak self] tab in
            self?.onSelectTab?(tab)
        }
        addSubview(tabStrip)

        newShowButton.translatesAutoresizingMaskIntoConstraints = false
        newShowButton.accessibilityLabel = "New Show"
        newShowButton.addTarget(self, action: #selector(newShowTapped), for: .touchUpInside)
        applyNewShowButtonAppearance()

        doneButton.isHidden = true
        doneButton.translatesAutoresizingMaskIntoConstraints = false
        doneButton.onTap = { [weak self] in
            guard let self else { return }
            if self.isSelecting {
                self.onDoneSelecting?()
            } else {
                self.onDoneArranging?()
            }
        }

        var selectConfig = UIButton.Configuration.filled()
        selectConfig.title = "Actions"
        selectConfig.baseBackgroundColor = .secondarySystemBackground
        selectConfig.baseForegroundColor = .label
        selectConfig.background.cornerRadius = 18
        selectConfig.contentInsets = NSDirectionalEdgeInsets(
            top: 7, leading: 14, bottom: 7, trailing: 14
        )
        selectConfig.titleTextAttributesTransformer =
            UIConfigurationTextAttributesTransformer { incoming in
                var outgoing = incoming
                outgoing.font = .systemFont(ofSize: 16, weight: .semibold)
                return outgoing
            }
        selectActionsButton.configuration = selectConfig
        selectActionsButton.showsMenuAsPrimaryAction = true
        selectActionsButton.isHidden = true
        selectActionsButton.translatesAutoresizingMaskIntoConstraints = false
        selectActionsButton.accessibilityLabel = "Selection actions"

        trailingStack.axis = .horizontal
        trailingStack.alignment = .center
        trailingStack.spacing = 6
        trailingStack.translatesAutoresizingMaskIntoConstraints = false
        // Search is on the tab row; Camera is the round button bottom-left.
        for button in [
            screenshotButton, lockButton, freezeButton, blackButton, settingsButton,
            addButton, addMusicButton, sortLibraryButton, addLibraryButton,
            newShowButton, selectActionsButton, doneButton
        ] {
            trailingStack.addArrangedSubview(button)
        }
        addSubview(trailingStack)
        addSubview(syncSpinner)
        if labelsLiveControls {
            let row = LiveControlsRowView(buttons: [
                screenshotButton, lockButton, freezeButton, blackButton
            ])
            row.onCompactChange = { [weak self] in self?.setLiveControlsCompact($0) }
            liveControlsRow = row
        }

        let leadingSafe = leadingNavStack.leadingAnchor.constraint(
            equalTo: leadingAnchor, constant: 16
        )
        let leadingBack = leadingNavStack.leadingAnchor.constraint(
            equalTo: backButton.trailingAnchor, constant: 4
        )
        leadingBack.isActive = false
        menuPillLeadingToSafe = leadingSafe
        menuPillLeadingToBack = leadingBack

        // Search icon, then the tabs. The search field, while up, covers the same
        // span, so the bar never grows.
        let searchToTabs = tabStrip.leadingAnchor.constraint(
            equalTo: searchButton.trailingAnchor, constant: Self.searchToTabsGap
        )
        syncSpinnerInRowConstraints = [
            syncSpinner.trailingAnchor.constraint(
                equalTo: trailingStack.leadingAnchor, constant: -8
            ),
            syncSpinner.centerYAnchor.constraint(equalTo: rowGuide.centerYAnchor)
        ]
        tabStripBelowConstraints = [
            tabStrip.topAnchor.constraint(equalTo: rowGuide.bottomAnchor),
            // The glass itself (not its tap area) starts on the page margin,
            // above the left edge of the cards.
            searchButton.leadingAnchor.constraint(
                equalTo: leadingAnchor, constant: Self.searchButtonLeading
            ),
            searchButton.centerYAnchor.constraint(
                equalTo: tabStrip.centerYAnchor, constant: Self.searchButtonDrop
            ),
            searchToTabs,
            tabStrip.trailingAnchor.constraint(
                lessThanOrEqualTo: trailingAnchor, constant: -12
            ),
            syncSpinner.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            syncSpinner.centerYAnchor.constraint(equalTo: tabStrip.centerYAnchor),
            searchRow.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            searchRow.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            searchRow.centerYAnchor.constraint(equalTo: tabStrip.centerYAnchor)
        ]
        tabStripInlineConstraints = [
            tabStrip.centerYAnchor.constraint(equalTo: rowGuide.centerYAnchor),
            searchButton.leadingAnchor.constraint(
                equalTo: leadingNavStack.trailingAnchor, constant: 8
            ),
            searchButton.centerYAnchor.constraint(
                equalTo: rowGuide.centerYAnchor, constant: Self.searchButtonDrop
            ),
            tabStrip.leadingAnchor.constraint(
                equalTo: searchButton.trailingAnchor, constant: Self.searchToTabsGap
            ),
            tabStrip.trailingAnchor.constraint(
                lessThanOrEqualTo: trailingStack.leadingAnchor, constant: -8
            ),
            searchRow.leadingAnchor.constraint(
                equalTo: leadingNavStack.trailingAnchor, constant: 16
            ),
            searchRow.trailingAnchor.constraint(
                equalTo: trailingStack.leadingAnchor, constant: -8
            ),
            searchRow.centerYAnchor.constraint(equalTo: rowGuide.centerYAnchor)
        ]
        // Full iPad canvas: the field takes the tabs' place, top left, at a
        // comfortable width (narrower when the trailing buttons need the room).
        let canvasWidth = searchRow.widthAnchor.constraint(equalToConstant: 440)
        canvasWidth.priority = .defaultHigh
        searchRowCanvasConstraints = [
            searchRow.leadingAnchor.constraint(equalTo: leadingNavStack.leadingAnchor),
            searchRow.trailingAnchor.constraint(
                lessThanOrEqualTo: trailingStack.leadingAnchor, constant: -12
            ),
            canvasWidth,
            searchRow.centerYAnchor.constraint(equalTo: rowGuide.centerYAnchor)
        ]
        tabStrip.setContentCompressionResistancePriority(.required, for: .horizontal)

        NSLayoutConstraint.activate([
            rowGuide.topAnchor.constraint(equalTo: topAnchor),
            rowGuide.leadingAnchor.constraint(equalTo: leadingAnchor),
            rowGuide.trailingAnchor.constraint(equalTo: trailingAnchor),
            rowGuide.heightAnchor.constraint(equalToConstant: Self.rowHeight),

            // Up through the status bar and out to the screen edges (the bar itself
            // stops at the safe area in landscape).
            topBackdrop.bottomAnchor.constraint(equalTo: bottomAnchor),
            topBackdrop.heightAnchor.constraint(equalToConstant: 400),
            topBackdrop.leadingAnchor.constraint(equalTo: leadingAnchor, constant: -120),
            topBackdrop.trailingAnchor.constraint(equalTo: trailingAnchor, constant: 120),

            searchButton.widthAnchor.constraint(equalToConstant: 36),
            searchButton.heightAnchor.constraint(equalToConstant: 36),
            canvasSearchButton.widthAnchor.constraint(equalToConstant: 36),
            canvasSearchButton.heightAnchor.constraint(equalToConstant: 36),

            searchRow.heightAnchor.constraint(equalToConstant: 36),
            searchField.leadingAnchor.constraint(equalTo: searchRow.leadingAnchor),
            searchField.topAnchor.constraint(equalTo: searchRow.topAnchor),
            searchField.bottomAnchor.constraint(equalTo: searchRow.bottomAnchor),
            cancelSearchButton.leadingAnchor.constraint(
                equalTo: searchField.trailingAnchor, constant: 10
            ),
            cancelSearchButton.trailingAnchor.constraint(equalTo: searchRow.trailingAnchor),
            cancelSearchButton.centerYAnchor.constraint(equalTo: searchRow.centerYAnchor),
            addMusicButton.widthAnchor.constraint(equalToConstant: 36),
            addMusicButton.heightAnchor.constraint(equalToConstant: 36),
            // Without a set size this menu button grew past its icon and sat the
            // "+" in from the right edge on the Library page.
            addLibraryButton.widthAnchor.constraint(equalToConstant: 36),
            addLibraryButton.heightAnchor.constraint(equalToConstant: 36),
            sortLibraryButton.widthAnchor.constraint(equalToConstant: 36),
            sortLibraryButton.heightAnchor.constraint(equalToConstant: 36),

            backButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            backButton.centerYAnchor.constraint(equalTo: rowGuide.centerYAnchor),
            backButton.widthAnchor.constraint(equalToConstant: 36),
            backButton.heightAnchor.constraint(equalToConstant: 36),

            leadingSafe,
            leadingNavStack.centerYAnchor.constraint(equalTo: rowGuide.centerYAnchor),
            leadingNavStack.heightAnchor.constraint(equalToConstant: 44),

            menuPill.heightAnchor.constraint(equalToConstant: 36),
            syncSpinner.widthAnchor.constraint(equalToConstant: 22),
            syncSpinner.heightAnchor.constraint(equalToConstant: 22),

            libraryButton.leadingAnchor.constraint(equalTo: menuPill.leadingAnchor),
            libraryButton.trailingAnchor.constraint(equalTo: menuPill.trailingAnchor),
            libraryButton.topAnchor.constraint(equalTo: menuPill.topAnchor),
            libraryButton.bottomAnchor.constraint(equalTo: menuPill.bottomAnchor),

            trailingStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            trailingStack.centerYAnchor.constraint(equalTo: rowGuide.centerYAnchor),

            addButton.widthAnchor.constraint(equalToConstant: 36),
            addButton.heightAnchor.constraint(equalToConstant: 36),
            settingsButton.widthAnchor.constraint(equalToConstant: 36),
            settingsButton.heightAnchor.constraint(equalToConstant: 36),
            screenshotButton.heightAnchor.constraint(equalToConstant: 36),
            lockButton.heightAnchor.constraint(equalToConstant: 36),
            freezeButton.heightAnchor.constraint(equalToConstant: 36),
            blackButton.heightAnchor.constraint(equalToConstant: 36),
            newShowButton.heightAnchor.constraint(equalToConstant: 36),
            selectActionsButton.heightAnchor.constraint(equalToConstant: 36),
            doneButton.heightAnchor.constraint(equalToConstant: 36),

            leadingNavStack.trailingAnchor.constraint(
                lessThanOrEqualTo: trailingStack.leadingAnchor, constant: -8
            )
        ])
        if !labelsLiveControls {
            NSLayoutConstraint.activate(
                [screenshotButton, lockButton, freezeButton, blackButton]
                    .map { $0.widthAnchor.constraint(equalToConstant: 36) }
            )
        }
        for button in [
            backButton, screenshotButton, lockButton, freezeButton, blackButton, settingsButton,
            addButton, addMusicButton, sortLibraryButton, addLibraryButton, newShowButton
        ] {
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        backButton.setContentHuggingPriority(.required, for: .horizontal)
        screenshotButton.setContentHuggingPriority(.required, for: .horizontal)
        lockButton.setContentHuggingPriority(.required, for: .horizontal)
        freezeButton.setContentHuggingPriority(.required, for: .horizontal)
        blackButton.setContentHuggingPriority(.required, for: .horizontal)
        applySizeClassChrome()
    }

    /// Toolbar-style icon button (plain SF Symbol, no stroked circle chrome).
    /// An iPhone shows Screenshot, Lock, Freeze and Blackout on their own row,
    /// with room for words. iPad keeps them as icons in the header.
    private var labelsLiveControls: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    private func liveControl(
        _ config: UIButton.Configuration, title: String
    ) -> UIButton.Configuration {
        labelsLiveControls
            ? Self.liveControlConfig(config, title: title, compact: compactLiveControls)
            : config
    }

    /// Sideways, the row shares a narrow column with the preview.
    private func setLiveControlsCompact(_ compact: Bool) {
        compactLiveControls = compact
        if let config = screenshotButton.configuration {
            screenshotButton.configuration = liveControl(config, title: LiveScreenshot.title)
        }
        applyLockButtonAppearance()
        applyFreezeButtonAppearance()
        applyBlackButtonAppearance()
    }

    /// The icon config with a smaller icon and its word, in the tabs' type.
    static func liveControlConfig(
        _ base: UIButton.Configuration, title: String, compact: Bool = false
    ) -> UIButton.Configuration {
        var config = base
        config.title = title
        config.image = base.image?.applyingSymbolConfiguration(
            UIImage.SymbolConfiguration(pointSize: compact ? 13 : 15, weight: .medium)
        )
        config.imagePadding = compact ? 3 : 4
        config.titleLineBreakMode = .byClipping
        let side: CGFloat = compact ? 4 : 6
        config.contentInsets = NSDirectionalEdgeInsets(
            top: 6, leading: side, bottom: 6, trailing: side
        )
        config.titleTextAttributesTransformer =
            UIConfigurationTextAttributesTransformer { incoming in
                var outgoing = incoming
                let font = HomeTabStripView.tabFont
                outgoing.font = compact ? font.withSize(font.pointSize - 2) : font
                return outgoing
            }
        return config
    }

    static func barIconConfig(
        systemName: String,
        symbolConfig: UIImage.SymbolConfiguration,
        foreground: UIColor = .label
    ) -> UIButton.Configuration {
        var config = UIButton.Configuration.plain()
        config.image = UIImage(systemName: systemName, withConfiguration: symbolConfig)
        config.baseForegroundColor = foreground
        config.contentInsets = NSDirectionalEdgeInsets(
            top: 6, leading: 6, bottom: 6, trailing: 6
        )
        return config
    }

    // MARK: - Menus

    /// Sets the dropdown title (`"Home"` on Home, show name in Show mode).
    /// - Parameter subtitle: Optional second line (e.g. "Live on iPad").
    func setCenterTitle(_ title: String, subtitle: String? = nil) {
        guard var config = libraryButton.configuration else { return }
        config.title = title
        config.subtitle = subtitle
        config.titleLineBreakMode = .byTruncatingTail
        config.subtitleLineBreakMode = .byTruncatingTail
        libraryButton.configuration = config
        if let subtitle {
            libraryButton.accessibilityLabel = "\(title) menu, \(subtitle)"
        } else {
            libraryButton.accessibilityLabel = "\(title) menu"
        }
    }

    /// Attaches the page dropdown (Home, Open Show, New Show, Library, Music, Recents).
    func setLibraryMenu(_ menu: UIMenu) {
        libraryButton.menu = menu
    }

    /// Updates iPad destination-tab selection (Home vs Show, Music pin).
    func setNavSelection(_ selection: HomeHeaderNavSelection) {
        navTabs.apply(selection)
        applySizeClassChrome()
    }

    /// Turns the text tabs on (the home screen pages) or off (iPad tabs, drawer).
    ///
    /// On also means: no back chevron (the Home tab returns), a solid backdrop so
    /// pages never scroll through the bar, and page-specific trailing controls.
    var showsTabStrip = false {
        didSet {
            guard showsTabStrip != oldValue else { return }
            applySizeClassChrome()
        }
    }

    /// Follows a swipe: the line under the tabs moves with the pager, and the
    /// search icon lights up as its page (one left of Home) comes in.
    func setPagerPosition(_ position: CGFloat) {
        tabStrip.setPosition(position)
        applySearchButtonTint()
    }

    private func applySearchButtonTint() {
        let color: UIColor = tabStrip.isSearchSlotCurrent ? .label : .secondaryLabel
        guard searchButton.configuration?.baseForegroundColor != color else { return }
        searchButton.configuration?.baseForegroundColor = color
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Where the line goes when the search page is in front: under the glass.
        if let glass = searchButton.imageView, glass.bounds.width > 0 {
            tabStrip.searchSlotFrame = glass.convert(glass.bounds, to: tabStrip)
        } else {
            tabStrip.searchSlotFrame = searchButton.convert(
                searchButton.bounds.insetBy(dx: 9, dy: 0), to: tabStrip
            )
        }
    }

    /// The page the pager is nearest; picks the trailing controls.
    func setTabPage(_ page: HomeTab) {
        guard tabPage != page else { return }
        tabPage = page
        applyTrailingChrome()
    }

    /// The whole-app search page is in front (or the pager is heading there).
    /// It has no "+" of its own, so every page's trailing controls hide.
    func setSearchPageInFront(_ inFront: Bool) {
        guard isOnSearchPage != inFront else { return }
        isOnSearchPage = inFront
        applyTrailingChrome()
    }

    /// Hides the Music "+" while a playlist (with its own bar) is open.
    func setMusicAddAvailable(_ available: Bool) {
        guard musicAddAvailable != available else { return }
        musicAddAvailable = available
        applyTrailingChrome()
    }

    /// Swaps the tab row for the search field and puts the cursor in it. The
    /// tabs come back when the search ends.
    func beginSearch(placeholder: String) {
        searchField.placeholder = placeholder
        searchField.text = ""
        isSearching = true
        applyTabRowContent(animated: true)
        applyTrailingChrome()
        applySyncSpinner()
        searchField.becomeFirstResponder()
        onOverlayStateChange?()
    }

    /// The text typed so far.
    var searchText: String { searchField.text ?? "" }

    /// Puts the keyboard away and keeps the field and its text.
    func dismissSearchKeyboard() {
        searchField.resignFirstResponder()
    }

    /// Hides the search field, clears it and brings the tabs back.
    func endSearch() {
        guard isSearching else { return }
        isSearching = false
        searchField.text = ""
        searchField.resignFirstResponder()
        applyTabRowContent(animated: true)
        applyTrailingChrome()
        applySyncSpinner()
        onOverlayStateChange?()
    }

    /// Tabs and search icon, or the search field, in the tab row.
    private func applyTabRowContent(animated: Bool) {
        let searching = isSearching && hasSearch
        let tabsShown = showsTabStrip && !searching
        // On the full iPad canvas the field covers the tab cluster instead.
        let canvasSearching = searching && !showsTabStrip
        if searching { searchRow.isHidden = false }
        if tabsShown { tabStrip.isHidden = false }
        leadingNavStack.isUserInteractionEnabled = !canvasSearching
        leadingNavStack.accessibilityElementsHidden = canvasSearching
        let apply = {
            self.searchRow.alpha = searching ? 1 : 0
            self.tabStrip.alpha = tabsShown ? 1 : 0
            self.leadingNavStack.alpha = canvasSearching ? 0 : 1
            self.applySearchButtonAppearance()
        }
        let finish = { (_: Bool) in
            self.searchRow.isHidden = !(self.isSearching && self.hasSearch)
            self.tabStrip.isHidden = !self.showsTabStrip || self.isSearching
        }
        if animated, window != nil, !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(
                withDuration: 0.18,
                delay: 0,
                options: [.beginFromCurrentState, .curveEaseInOut],
                animations: apply,
                completion: finish
            )
        } else {
            apply()
            finish(true)
        }
    }

    /// Attaches the Music page's add menu (Add Music, New Playlist) to its "+".
    func setMusicAddMenu(_ menu: UIMenu) {
        addMusicButton.menu = menu
    }

    /// Attaches the system add menu to the "+" control (primary action).


    /// Attaches the Library page's add menu to its "+" control.
    func setLibraryAddMenu(_ menu: UIMenu) {
        addLibraryButton.menu = menu
    }

    /// Attaches the Library page's Sort menu; `value` is the current choice, for VoiceOver.
    func setLibrarySortMenu(_ menu: UIMenu, value: String) {
        sortLibraryButton.menu = menu
        sortLibraryButton.accessibilityValue = value
    }

    /// Testing only: the Library page's Sort shows (always with its "+").
    var isLibrarySortVisible: Bool { !sortLibraryButton.isHidden }

    // MARK: - Actions

    @objc private func backTapped() {
        onGoBack?()
    }

    @objc private func lockTapped() {
        onToggleLiveLock?()
    }

    @objc private func blackTapped() {
        onPresentBlack?()
    }

    @objc private func freezeTapped() {
        onToggleFreeze?()
    }

    @objc private func settingsTapped() {
        onOpenSettings?()
    }

    @objc private func newShowTapped() {
        onNewShow?()
    }

    // MARK: - State

    /// Show-mode trailing chrome (Settings, +, Lock / Blackout when live).
    func setShowModeChrome(_ showMode: Bool) {
        guard showsShowChrome != showMode else { return }
        showsShowChrome = showMode
        applySizeClassChrome()
        libraryButton.accessibilityHint = showMode
            ? "Open Show, New Show, Camera Mode, and Recent Shows"
            : "Open Show, New Show, Camera Mode, Settings, and Recent Shows"
    }

    /// Lock + Blackout: every open Show. With a display or EclipseTV they act on
    /// the audience; with nothing connected Practice Mode (always on since
    /// 2026-11-25) makes the hero the output, so they rehearse there. Home has none.
    var showsLiveOutputChrome: Bool {
        showsShowChrome
    }

    /// Reflects whether live output is locked (amber lock control).
    func setLiveLocked(_ locked: Bool) {
        guard isLiveLocked != locked else { return }
        isLiveLocked = locked
        UIView.animate(withDuration: 0.22, delay: 0, options: .curveEaseInOut) {
            self.applyLockButtonAppearance()
            self.layoutIfNeeded()
        }
    }

    /// Reflects whether blackout is the live AirPlay source.
    func setBlackLive(_ live: Bool) {
        guard isBlackLive != live else { return }
        isBlackLive = live
        UIView.animate(withDuration: 0.22, delay: 0, options: .curveEaseInOut) {
            self.applyBlackButtonAppearance()
            self.layoutIfNeeded()
        }
    }

    /// Reflects whether Freeze holds the audience screen (blue snowflake).
    func setFrozen(_ frozen: Bool) {
        guard isFrozen != frozen else { return }
        isFrozen = frozen
        UIView.animate(withDuration: 0.22, delay: 0, options: .curveEaseInOut) {
            self.applyFreezeButtonAppearance()
            self.layoutIfNeeded()
        }
    }

    /// Reflects Blackout's colour (VoiceOver name and the long-press menu tick).
    func setBlankKind(_ kind: OutputBlankKind) {
        guard blankKind != kind else { return }
        blankKind = kind
        applyBlackButtonAppearance()
    }

    /// Enters or leaves arrange mode, where Done replaces the trailing controls.
    func setArranging(_ arranging: Bool) {
        isArranging = arranging
        if arranging { isSelecting = false }
        applyEditingChrome()
    }

    /// Enters or leaves Show multi-select; `actionsMenu` is shown when items are checked.
    func setSelecting(_ selecting: Bool, actionsMenu: UIMenu?) {
        isSelecting = selecting
        if selecting { isArranging = false }
        selectActionsButton.menu = actionsMenu
        selectActionsButton.isHidden = !selecting || actionsMenu == nil
        selectActionsButton.accessibilityLabel = "Selection actions"
        applyEditingChrome()
    }

    private func applyEditingChrome() {
        let editing = isArranging || isSelecting
        libraryButton.isEnabled = !editing
        menuPill.alpha = editing ? 0.45 : 1
        navTabs.isUserInteractionEnabled = !editing
        navTabs.alpha = editing ? 0.45 : 1
        tabStrip.setEnabled(!editing)
        applySizeClassChrome()
        onOverlayStateChange?()
        doneButton.accessibilityLabel = isSelecting
            ? "Done selecting"
            : "Done arranging"
        doneButton.accessibilityHint = isSelecting
            ? "Leaves select mode"
            : "Saves the new order"
    }

    /// Show mode: chevron left of the dropdown. Hidden on Home, while editing,
    /// and on iPad tabs (Home is the return control).
    private func applyBackButtonChrome() {
        let show = showsShowChrome && !isArranging && !isSelecting
            && !showsDestinationTabs && !showsTabStrip
        backButton.isHidden = !show
        backButton.isEnabled = show
        menuPillLeadingToSafe?.isActive = !show
        menuPillLeadingToBack?.isActive = show
    }

    /// Compact dropdown vs iPad destination tabs, plus trailing/back that
    /// depend on that choice.
    private func applySizeClassChrome() {
        applyTabStripPlacement()
        applyLeadingNavChrome()
        applyTrailingChrome()
        applyBackButtonChrome()
    }

    /// Text tabs under the row (upright) or inside it (phone landscape).
    private func applyTabStripPlacement() {
        applyTabRowContent(animated: false)
        topBackdrop.isHidden = !showsTabStrip
        backgroundColor = showsTabStrip ? .systemBackground : .clear
        let inline = traitCollection.verticalSizeClass == .compact
        NSLayoutConstraint.deactivate(
            tabStripBelowConstraints + tabStripInlineConstraints + searchRowCanvasConstraints
                + syncSpinnerInRowConstraints
        )
        if !showsTabStrip || inline {
            NSLayoutConstraint.activate(syncSpinnerInRowConstraints)
        }
        guard showsTabStrip else {
            if showsDestinationTabs { NSLayoutConstraint.activate(searchRowCanvasConstraints) }
            return
        }
        NSLayoutConstraint.activate(
            inline ? tabStripInlineConstraints : tabStripBelowConstraints
        )
    }

    /// Compact dropdown vs iPad destination tabs.
    private func applyLeadingNavChrome() {
        let tabs = showsDestinationTabs
        // Both sit in a stack view, and this runs more than once while the window
        // changes size (an iPhone Duo unfolding, Split View). A stack view counts
        // repeated `isHidden` writes made inside an animation, which left the tabs
        // hidden and the dropdown squeezed to nothing. So: write only on a real
        // change, and never as part of the resize animation.
        UIView.performWithoutAnimation {
            if menuPill.isHidden != tabs { menuPill.isHidden = tabs }
            if navTabs.isHidden == tabs { navTabs.isHidden = !tabs }
            if canvasSearchButton.isHidden == tabs { canvasSearchButton.isHidden = !tabs }
            leadingNavStack.layoutIfNeeded()
        }
        applySyncSpinner()
    }

    /// Show pages only, and not while cards are being arranged or selected.
    private func applySyncSpinner() {
        // The search field covers the tab row and, on iPad, the tabs.
        syncSpinner.isHidden = !(isSyncingFromCloud && showsShowChrome
            && !isArranging && !isSelecting && !isSearching)
    }

    @objc private func syncActivityChanged() {
        isSyncingFromCloud = CloudSyncActivity.shared.isSyncing
    }

    private var isSyncingFromCloud = CloudSyncActivity.shared.isSyncing {
        didSet { applySyncSpinner() }
    }

    /// Testing only: drives the spinner without iCloud.
    func setSyncingFromCloud(_ syncing: Bool) {
        isSyncingFromCloud = syncing
    }

    var isSyncSpinnerVisible: Bool { !syncSpinner.isHidden }

    /// iPad full-width header shows Home / Show / Library tabs.
    var showsDestinationTabs: Bool {
        destinationTabsOverride ?? HomeHeaderNavLayout.showsDestinationTabs(
            horizontalSizeClass: traitCollection.horizontalSizeClass,
            verticalSizeClass: traitCollection.verticalSizeClass
        )
    }

    /// Testing only. Forces tab vs dropdown chrome; `nil` follows size class.
    var destinationTabsOverride: Bool? {
        didSet { applySizeClassChrome() }
    }

    private func applyTrailingChrome() {
        let editing = isArranging || isSelecting
        doneButton.isHidden = !editing
        if !isSelecting {
            selectActionsButton.isHidden = true
            selectActionsButton.menu = nil
        }
        applySearchButtonAppearance()
        // Library and Music get their own control; Home and Show keep theirs;
        // the search page gets none.
        let visible = HomeHeaderTrailingControls.visible(for: .init(
            isEditingTiles: editing,
            showsTabStrip: showsTabStrip,
            tabPage: tabPage,
            isOnSearchPage: isOnSearchPage,
            musicAddAvailable: musicAddAvailable,
            showsShowChrome: showsLiveOutputChrome,
            showsDestinationTabs: showsDestinationTabs
        ))
        addMusicButton.isHidden = !visible.addMusic
        addLibraryButton.isHidden = !visible.addLibrary
        sortLibraryButton.isHidden = !visible.addLibrary
        screenshotButton.isHidden = !visible.liveOutput
        lockButton.isHidden = !visible.liveOutput
        freezeButton.isHidden = !visible.liveOutput
        blackButton.isHidden = !visible.liveOutput
        settingsButton.isHidden = !visible.settings
        addButton.isHidden = !visible.add
        newShowButton.isHidden = !visible.newShow
    }

    /// Testing only: Screenshot shows with Lock, Freeze and Blackout.
    var isScreenshotButtonVisible: Bool { !screenshotButton.isHidden }

    /// Testing only: the trailing buttons currently showing.
    var visibleTrailingControls: HomeHeaderTrailingControls {
        HomeHeaderTrailingControls(
            add: !addButton.isHidden,
            addMusic: !addMusicButton.isHidden,
            addLibrary: !addLibraryButton.isHidden,
            newShow: !newShowButton.isHidden,
            settings: !settingsButton.isHidden,
            liveOutput: !lockButton.isHidden
        )
    }

    /// Search covers the whole app, so it works from every page (owner's call
    /// 2026-11-26); only arranging or selecting cards turns it off.
    var isSearchAvailable: Bool {
        hasSearch && !isArranging && !isSelecting
    }

    /// The header offers search: the tab row (iPhone, narrow iPad windows) or
    /// the Home / Show / Library tabs on a full iPad canvas.
    var hasSearch: Bool {
        showsTabStrip || showsDestinationTabs
    }

    /// Testing only: the full-canvas search icon is showing.
    var isCanvasSearchButtonVisible: Bool { !canvasSearchButton.isHidden }

    /// The search icon keeps its place left of Home on every page, so the tabs
    /// never shift sideways: dimmed while cards are being arranged or selected,
    /// and out of the way while its field is up.
    private func applySearchButtonAppearance() {
        searchButton.isHidden = !showsTabStrip
        let available = isSearchAvailable
        searchButton.isEnabled = available
        searchButton.alpha = isSearching ? 0 : (available ? 1 : 0.3)
        applySearchButtonTint()
        searchButton.accessibilityElementsHidden = isSearching
        canvasSearchButton.isEnabled = available
        canvasSearchButton.alpha = available ? 1 : 0.3
    }

    /// Reflects EclipseTV (Multipeer) state. Combined with `setPresenting` for AirPlay.
    func setConnectionState(_ state: ConnectionDisplayState) {
        connectionState = state
        applyTrailingChrome()
        setAddEnabled(true)
    }

    /// Updates whether an external display is available for presentation.
    func setPresenting(_ presenting: Bool) {
        isAirPlayConnected = presenting
        applyTrailingChrome()
    }

    /// Enables or disables the "+" button (e.g. dimmed during a transfer).
    func setAddEnabled(_ enabled: Bool) {
        addButton.isEnabled = enabled
        addButton.alpha = enabled ? 1.0 : 0.4
    }

    /// The "+" button, exposed so callers can anchor popovers (iPad action sheets) to it.
    var addAnchor: UIView { addButton }

    /// The page title control, for anchoring Show-related popovers.
    var libraryAnchor: UIView { showsDestinationTabs ? navTabs : libraryButton }

    /// New Show control, for anchoring popovers when "+" is hidden on Home.
    var newShowAnchor: UIView { newShowButton }

    private func applyLockButtonAppearance() {
        let symbolConfig = UIImage.SymbolConfiguration(pointSize: 20, weight: .regular)
        // Same lock glyph both ways — amber fill already marks the active state.
        let name = "lock.fill"
        if isLiveLocked {
            var config = UIButton.Configuration.filled()
            config.image = UIImage(systemName: name, withConfiguration: symbolConfig)
            config.baseForegroundColor = .white
            config.baseBackgroundColor = .systemOrange
            config.cornerStyle = .capsule
            config.contentInsets = NSDirectionalEdgeInsets(
                top: 6, leading: 6, bottom: 6, trailing: 6
            )
            lockButton.configuration = liveControl(config, title: "Lock")
        } else {
            lockButton.configuration = liveControl(
                Self.barIconConfig(systemName: name, symbolConfig: symbolConfig),
                title: "Lock"
            )
        }
        lockButton.accessibilityValue = isLiveLocked ? "On" : "Off"
    }

    private func applyBlackButtonAppearance() {
        let symbolConfig = UIImage.SymbolConfiguration(pointSize: 20, weight: .regular)
        // Always fill — matches lock / settings; active state is the blue capsule.
        let name = "moon.fill"
        if isBlackLive {
            var config = UIButton.Configuration.filled()
            config.image = UIImage(systemName: name, withConfiguration: symbolConfig)
            config.baseForegroundColor = .white
            config.baseBackgroundColor = .accent
            config.cornerStyle = .capsule
            config.contentInsets = NSDirectionalEdgeInsets(
                top: 6, leading: 6, bottom: 6, trailing: 6
            )
            blackButton.configuration = liveControl(config, title: blankKind.title)
        } else {
            blackButton.configuration = liveControl(
                Self.barIconConfig(systemName: name, symbolConfig: symbolConfig),
                title: blankKind.title
            )
        }
        blackButton.accessibilityValue = isBlackLive ? "On" : "Off"
        blackButton.accessibilityLabel = blankKind.title
        blackButton.menu = blankKindMenu()
    }

    /// Long-press menu on Blackout: Black or White, the current one ticked.
    private func blankKindMenu() -> UIMenu {
        let actions = OutputBlankKind.allCases.map { kind in
            UIAction(
                title: kind.title,
                image: UIImage(systemName: kind.systemImage),
                state: kind == blankKind ? .on : .off
            ) { [weak self] _ in
                self?.onSelectBlankKind?(kind)
            }
        }
        return UIMenu(title: "Blackout Color", children: actions)
    }

    private func applyFreezeButtonAppearance() {
        let symbolConfig = UIImage.SymbolConfiguration(pointSize: 20, weight: .regular)
        // Same snowflake both ways, as on the Mac; the blue capsule marks "on".
        let name = "snowflake"
        if isFrozen {
            var config = UIButton.Configuration.filled()
            config.image = UIImage(systemName: name, withConfiguration: symbolConfig)
            config.baseForegroundColor = .white
            config.baseBackgroundColor = .accent
            config.cornerStyle = .capsule
            config.contentInsets = NSDirectionalEdgeInsets(
                top: 6, leading: 6, bottom: 6, trailing: 6
            )
            freezeButton.configuration = liveControl(config, title: "Freeze")
        } else {
            freezeButton.configuration = liveControl(
                Self.barIconConfig(systemName: name, symbolConfig: symbolConfig),
                title: "Freeze"
            )
        }
        freezeButton.accessibilityValue = isFrozen ? "On" : "Off"
    }

    private func applyNewShowButtonAppearance() {
        var config = UIButton.Configuration.filled()
        config.title = "+ New Show"
        config.baseForegroundColor = .white
        config.baseBackgroundColor = .accent
        config.cornerStyle = .capsule
        config.contentInsets = NSDirectionalEdgeInsets(
            top: 7, leading: 14, bottom: 7, trailing: 14
        )
        config.titleTextAttributesTransformer =
            UIConfigurationTextAttributesTransformer { incoming in
                var outgoing = incoming
                outgoing.font = .systemFont(ofSize: 15, weight: .semibold)
                return outgoing
            }
        newShowButton.configuration = config
    }
}
