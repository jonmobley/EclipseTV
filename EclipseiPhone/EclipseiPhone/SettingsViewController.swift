//
//  SettingsViewController.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import SafariServices
import UIKit

/// Companion settings root: drill into display, transition, camera, EclipseTV,
/// Guided Access, and Getting Started.
/// When a Show is open, a top section hosts the name field (trash on the same
/// row).
final class SettingsViewController: UITableViewController, UITextFieldDelegate {

    /// Invoked when the known-TV list changes so the host can refresh the grid/title.
    var onLibrariesChanged: (() -> Void)?
    /// Invoked when the sync-all preference changes.
    var onSyncPreferenceChanged: ((Bool) -> Void)?
    /// Invoked when the user wants to connect / enter a pairing code.
    var onConnect: (() -> Void)?
    /// Invoked when the user stops an in-progress Multipeer search.
    var onStopConnecting: (() -> Void)?
    /// Invoked when a known TV is chosen (switch library / reconnect).
    var onSelectTV: ((String) -> Void)?
    /// Invoked when Enter Share Code is chosen (host dismisses then prompts for code).
    var onEnterShareCode: (() -> Void)?

    /// Open Show name when Settings should offer show editing; `nil` on Home.
    var openShowName: String?
    /// Open Show id for per-Show prefs (name, share, delete). `nil` on Home.
    var openShowId: UUID?
    var onShareShow: (() -> Void)?
    /// Invoked when Export media is chosen for the open Show.
    var onExportShowMedia: (() -> Void)?
    /// Invoked when Download for Offline is chosen for the open Show.
    var onDownloadShowOffline: (() -> Void)?
    /// Invoked after the user confirms Delete Show. Host deletes and dismisses.
    var onDeleteShow: (() -> Void)?

    /// Whether the Eclipse Screens row is shown (debug and TestFlight builds). Tests set it.
    var offersScreens = ScreensConfig.isOffered

    private let showNameField = UITextField()
    private let deleteShowButton = UIButton(type: .system)

    /// Current Multipeer link state; host updates via `setConnectionState(_:)`.
    private(set) var connectionState: ConnectionDisplayState = .paused

    private enum Section: Hashable {
        case show
        case showCardTitles
        case playback
        case notes
        case showSharing
        case eclipseTV
        case eclipseMac
        case questPoll
        case recommendations
        case help
    }

    private enum ShowSharingRow: Int, CaseIterable {
        case shareThisShow
        case exportMedia
        case downloadOffline
        case enterShareCode
    }

    private enum PlaybackRow: Int, CaseIterable {
        case displayMode
        case transition
        case websiteTextSize
        case pauseMusicForVideo
    }

    /// Rows under the "Eclipse TV" heading: the Apple TV link, then the box TVs
    /// (only in builds that offer them).
    private enum EclipseTVRow {
        case appleTV
        case boxTVs
    }

    private var eclipseTVRows: [EclipseTVRow] {
        offersScreens ? [.appleTV, .boxTVs] : [.appleTV]
    }

    private enum MacRow: Int, CaseIterable {
        case remote
        case phoneCamera
    }

    private enum HelpRow: Int, CaseIterable {
        case gettingStarted
        case welcome
        case support
        case privacyPolicy
    }

    static let supportURL = URL(string: "https://moxieapps.io/eclipse/support")!
    static let privacyPolicyURL = URL(string: "https://moxieapps.io/eclipse/privacy")!

    private var sections: [Section] {
        var result: [Section] = []
        if openShowName != nil {
            result.append(.show)
            result.append(.showCardTitles)
        }
        result.append(contentsOf: [.playback, .notes])
        if !showSharingRows.isEmpty {
            result.append(.showSharing)
        }
        result.append(contentsOf: [.eclipseTV, .eclipseMac, .questPoll, .recommendations, .help])
        return result
    }

    private var showSharingRows: [ShowSharingRow] {
        var rows: [ShowSharingRow] = openShowName != nil
            ? [.shareThisShow, .exportMedia, .downloadOffline] : []
        if AlbumConfig.offersAccountCodeEntry || AlbumBrowserStore.shared.hasAccountConfigured {
            rows.append(.enterShareCode)
        }
        return rows
    }

    // MARK: - Lifecycle

    init() {
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Settings"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .done, target: self, action: #selector(doneTapped)
        )
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "showName")
        tableView.keyboardDismissMode = .interactive
        tableView.tableFooterView = makeCopyrightFooter()
        configureShowNameField()
        configureDeleteShowButton()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(displayModeDidChange),
            name: ExternalOutputSettings.didChangeNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(guidedAccessStatusDidChange),
            name: UIAccessibility.guidedAccessStatusDidChangeNotification,
            object: nil
        )
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        guard !showNameField.isFirstResponder else { return }
        tableView.reloadData()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isBeingDismissed || navigationController?.isBeingDismissed == true {
            commitShowName(revertOnFailure: true)
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    /// Updates the EclipseTV summary and any open EclipseTV detail page.
    func setConnectionState(_ state: ConnectionDisplayState) {
        connectionState = state
        guard isViewLoaded else { return }
        if let index = sections.firstIndex(of: .eclipseTV) {
            tableView.reloadSections(IndexSet(integer: index), with: .none)
        }
        if let detail = navigationController?.topViewController
            as? SettingsEclipseTVViewController {
            detail.setConnectionState(state)
        }
    }

    /// Opens the EclipseTV detail page (e.g. after opening Settings from Ready).
    func scrollToEclipseTVSection() {
        guard isViewLoaded else { return }
        pushEclipseTV()
    }

    private func makeCopyrightFooter() -> UIView {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
            ?? "1.0"
        let label = UILabel()
        label.text = "Eclipse \(version)\nCopyright © 2026 Moxie LLC. All rights reserved."
        label.font = .preferredFont(forTextStyle: .caption2)
        label.textColor = .secondaryLabel
        label.textAlignment = .center
        label.numberOfLines = 0
        label.frame = CGRect(x: 0, y: 0, width: tableView.bounds.width, height: 56)
        return label
    }

    @objc private func doneTapped() {
        commitShowName(revertOnFailure: true)
        dismiss(animated: true)
    }

    @objc private func displayModeDidChange() {
        if let index = sections.firstIndex(of: .playback) {
            tableView.reloadSections(IndexSet(integer: index), with: .none)
        }
    }

    // MARK: - Pause Music for Video

    private func configurePauseMusicForVideoCell(
        _ cell: UITableViewCell,
        config: inout UIListContentConfiguration
    ) {
        cell.accessoryType = .none
        cell.selectionStyle = .none
        config.text = "Pause Music for Video"
        config.secondaryText = nil
        let toggle = UISwitch()
        toggle.isOn = ExternalOutputSettings.pauseMusicForVideo
        toggle.accessibilityLabel = "Pause Music for Video"
        toggle.addTarget(
            self,
            action: #selector(pauseMusicForVideoChanged(_:)),
            for: .valueChanged
        )
        cell.accessoryView = toggle
    }

    @objc private func pauseMusicForVideoChanged(_ sender: UISwitch) {
        ExternalOutputSettings.pauseMusicForVideo = sender.isOn
    }

    @objc private func guidedAccessStatusDidChange() {
        if let index = sections.firstIndex(of: .recommendations) {
            tableView.reloadSections(IndexSet(integer: index), with: .none)
        }
    }

    // MARK: - Table Data

    override func numberOfSections(in tableView: UITableView) -> Int {
        sections.count
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch sections[section] {
        case .show: return 1
        case .showCardTitles: return 1
        case .playback: return PlaybackRow.allCases.count
        case .notes: return 1
        case .showSharing: return showSharingRows.count
        case .eclipseTV: return eclipseTVRows.count
        case .eclipseMac: return MacRow.allCases.count
        case .questPoll: return 1
        case .recommendations: return 1
        case .help: return HelpRow.allCases.count
        }
    }

    override func tableView(
        _ tableView: UITableView,
        titleForHeaderInSection section: Int
    ) -> String? {
        switch sections[section] {
        case .show:
            return "Show"
        case .showCardTitles: return nil
        case .playback: return "Playback"
        case .notes: return "Notes"
        case .showSharing: return "Show Sharing"
        case .eclipseTV: return "Eclipse TV"
        case .eclipseMac: return "Eclipse for Mac"
        case .questPoll: return "Queso"
        case .recommendations: return GuidedAccessRecommendation.settingsHeader
        case .help: return "Help"
        }
    }

    override func tableView(
        _ tableView: UITableView,
        titleForFooterInSection section: Int
    ) -> String? {
        switch sections[section] {
        case .showCardTitles:
            return Self.cardTitlesFooter
        case .notes:
            return "Notes stay attached to each image. Always shows an empty Note "
                + "card on Preview so you can add notes while browsing."
        case .eclipseTV:
            let appleTV = "Link an Apple TV running Eclipse to sync Shows and present over Multipeer. "
                + "AirPlay still works without an Apple TV link."
            guard offersScreens else { return appleTV }
            return appleTV + " Under TVs, see your Eclipse TV boxes, use the remote, and send a "
                + "notification. In testing: the TVs page is not in the App Store version yet."
        case .showSharing:
            let joinLine = showSharingRows.contains(.enterShareCode)
                ? " Enter a code here to join someone else's Show." : ""
            return "Share this show invites collaborators over iCloud. "
                + "Export media saves images, videos, slideshows, and PDFs "
                + "as a numbered ZIP. Download for Offline puts every photo and "
                + "video on this iPhone so the Show plays without internet." + joinLine
        case .eclipseMac:
            return "Control Eclipse on a Mac, or send this iPhone’s camera as a "
                + "live source (any Apple ID, same Wi‑Fi)."
        case .questPoll:
            return "Live polls and Q&A. Sign in, see your plan, or manage your account."
        case .recommendations:
            return GuidedAccessRecommendation.settingsFooter
        case .playback:
            return "When on, unmuted videos and website media pause Background Music. "
                + "When off, music keeps playing."
        case .show, .help:
            return nil
        }
    }

    override func tableView(
        _ tableView: UITableView,
        cellForRowAt indexPath: IndexPath
    ) -> UITableViewCell {
        if sections[indexPath.section] == .show {
            let cell = tableView.dequeueReusableCell(
                withIdentifier: "showName", for: indexPath
            )
            configureShowNameCell(cell)
            return cell
        }

        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        var config = cell.defaultContentConfiguration()
        cell.accessoryType = .disclosureIndicator
        cell.accessoryView = nil
        cell.selectionStyle = .default
        cell.isUserInteractionEnabled = true

        switch sections[indexPath.section] {
        case .show:
            break
        case .showCardTitles:
            configureCardTitlesCell(cell, config: &config)
        case .playback:
            switch PlaybackRow(rawValue: indexPath.row) {
            case .displayMode:
                config.text = "Display Mode"
                config.secondaryText = displayModeSummary()
            case .transition:
                config.text = "Content Transition"
                config.secondaryText = ExternalOutputSettings.contentTransition.rawValue
            case .websiteTextSize:
                config.text = "Website Text Size"
                config.secondaryText = ExternalOutputSettings.webTextSize.rawValue
            case .pauseMusicForVideo:
                configurePauseMusicForVideoCell(cell, config: &config)
            case .none:
                break
            }
        case .notes:
            config.text = "Show Notes Section"
            config.secondaryText = MediaNoteStore.visibility.summary
            config.image = UIImage(systemName: "note.text")
        case .showSharing:
            configureShowSharingCell(cell, config: &config, row: indexPath.row)
        case .eclipseTV:
            switch eclipseTVRows[indexPath.row] {
            case .appleTV:
                config.text = "Apple TV"
                config.secondaryText = eclipseTVSummary()
                config.image = UIImage(systemName: "tv")
            case .boxTVs:
                config.text = "TVs"
                config.secondaryText = "Remote and notifications"
                config.image = UIImage(systemName: "tv")
            }
        case .eclipseMac:
            switch MacRow(rawValue: indexPath.row) {
            case .remote:
                config.text = "Connect to Mac"
                config.secondaryText = "Remote control"
                config.image = UIImage(systemName: "desktopcomputer")
            case .phoneCamera:
                config.text = "Camera Mode"
                config.secondaryText = "Send this camera to Eclipse on a Mac"
                config.image = UIImage(systemName: "web.camera")
            case .none:
                break
            }
        case .questPoll:
            config.text = "Queso Account"
            config.secondaryText = LivePollAccountStore.isSignedIn ? "Signed in" : "Not signed in"
            config.image = UIImage(systemName: "chart.bar.fill")
        case .recommendations:
            config.text = GuidedAccessRecommendation.rowTitle
            config.secondaryText = GuidedAccessRecommendation.statusText
            config.image = UIImage(systemName: "lock.iphone")
        case .help:
            switch HelpRow(rawValue: indexPath.row) {
            case .gettingStarted:
                config.text = "Getting Started"
                config.secondaryText = "Learn the basics"
                config.image = UIImage(systemName: "questionmark.circle")
            case .welcome:
                config.text = "Show Welcome Again"
                config.secondaryText = nil
                config.image = UIImage(systemName: "hand.wave")
            case .support:
                config.text = "Support"
                config.secondaryText = "Questions and contact"
                config.image = UIImage(systemName: "lifepreserver")
            case .privacyPolicy:
                config.text = "Privacy Policy"
                config.image = UIImage(systemName: "hand.raised")
            case .none:
                break
            }
        }

        cell.contentConfiguration = config
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch sections[indexPath.section] {
        case .show:
            showNameField.becomeFirstResponder()
        case .showCardTitles:
            break
        case .playback:
            switch PlaybackRow(rawValue: indexPath.row) {
            case .displayMode:
                navigationController?.pushViewController(
                    SettingsDisplayModeViewController(openShowId: openShowId), animated: true
                )
            case .transition:
                navigationController?.pushViewController(
                    SettingsTransitionViewController(), animated: true
                )
            case .websiteTextSize:
                navigationController?.pushViewController(
                    SettingsWebTextSizeViewController(), animated: true
                )
            case .pauseMusicForVideo, .none:
                break
            }
        case .notes:
            navigationController?.pushViewController(
                SettingsNotesViewController(), animated: true
            )
        case .showSharing:
            handleShowSharingRow(indexPath.row)
        case .eclipseTV:
            switch eclipseTVRows[indexPath.row] {
            case .appleTV:
                pushEclipseTV()
            case .boxTVs:
                navigationController?.pushViewController(ScreensViewController(), animated: true)
            }
        case .eclipseMac:
            switch MacRow(rawValue: indexPath.row) {
            case .remote:
                presentMacRemote()
            case .phoneCamera:
                presentPhoneCameraSend()
            case .none:
                break
            }
        case .questPoll:
            navigationController?.pushViewController(
                SettingsQuestPollViewController(), animated: true
            )
        case .recommendations:
            navigationController?.pushViewController(
                SettingsGuidedAccessViewController(), animated: true
            )
        case .help:
            switch HelpRow(rawValue: indexPath.row) {
            case .gettingStarted:
                pushGettingStarted()
            case .welcome:
                present(WelcomeViewController(offersFirstShow: false), animated: true)
            case .support:
                present(SFSafariViewController(url: Self.supportURL), animated: true)
            case .privacyPolicy:
                present(SFSafariViewController(url: Self.privacyPolicyURL), animated: true)
            case .none:
                break
            }
        }
    }

    // MARK: - Show Editing

    private func configureShowNameField() {
        showNameField.placeholder = "Show name"
        showNameField.accessibilityLabel = "Show name"
        showNameField.autocapitalizationType = .words
        showNameField.clearButtonMode = .whileEditing
        showNameField.returnKeyType = .done
        showNameField.enablesReturnKeyAutomatically = true
        showNameField.font = .preferredFont(forTextStyle: .body)
        showNameField.adjustsFontForContentSizeCategory = true
        showNameField.delegate = self
        UserDisplayName.configureTextField(showNameField)
        showNameField.addTarget(
            self,
            action: #selector(showNameEditingChanged),
            for: .editingChanged
        )
    }

    private func configureDeleteShowButton() {
        deleteShowButton.setImage(
            UIImage(
                systemName: "trash",
                withConfiguration: UIImage.SymbolConfiguration(
                    pointSize: 17, weight: .medium
                )
            ),
            for: .normal
        )
        deleteShowButton.tintColor = .systemRed
        deleteShowButton.accessibilityLabel = "Delete Show"
        deleteShowButton.frame = CGRect(x: 0, y: 0, width: 44, height: 44)
        deleteShowButton.addTarget(
            self, action: #selector(confirmDeleteShow), for: .touchUpInside
        )
    }

    private func configureShowNameCell(_ cell: UITableViewCell) {
        cell.accessoryType = .none
        cell.accessoryView = deleteShowButton
        cell.selectionStyle = .none
        cell.contentConfiguration = nil
        if !showNameField.isFirstResponder {
            showNameField.text = openShowName
            showNameField.textColor = .label
        }
        installShowNameField(in: cell)
    }

    private func installShowNameField(in cell: UITableViewCell) {
        showNameField.removeFromSuperview()
        showNameField.translatesAutoresizingMaskIntoConstraints = false
        cell.contentView.addSubview(showNameField)
        NSLayoutConstraint.activate([
            showNameField.leadingAnchor.constraint(
                equalTo: cell.contentView.layoutMarginsGuide.leadingAnchor
            ),
            showNameField.trailingAnchor.constraint(
                equalTo: cell.contentView.layoutMarginsGuide.trailingAnchor
            ),
            showNameField.topAnchor.constraint(
                equalTo: cell.contentView.topAnchor, constant: 12
            ),
            showNameField.bottomAnchor.constraint(
                equalTo: cell.contentView.bottomAnchor, constant: -12
            )
        ])
    }

    /// Confirm in-place so Cancel can stay in Settings.
    @objc private func confirmDeleteShow() {
        showNameField.resignFirstResponder()
        let name = openShowName ?? "this Show"
        let alert = UIAlertController(
            title: "Delete Show?",
            message: "“\(name)” is removed from Home. Its images and videos stay on this iPhone and any linked Apple TV.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak self] _ in
            self?.onDeleteShow?()
        })
        present(alert, animated: true)
    }

    @objc private func showNameEditingChanged() {
        let raw = showNameField.text ?? ""
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let taken = !trimmed.isEmpty
            && LocalAlbumStore.shared.isNameTaken(trimmed, excluding: openShowId)
        showNameField.textColor = taken ? .systemRed : .label
    }

    /// Saves the field when the name is valid; otherwise restores the current name.
    @discardableResult
    private func commitShowName(revertOnFailure: Bool) -> Bool {
        guard let id = openShowId else { return true }
        let current = openShowName ?? ""
        guard let trimmed = UserDisplayName.normalized(showNameField.text ?? "") else {
            showNameField.text = current
            showNameField.textColor = .label
            return true
        }
        if trimmed == current {
            showNameField.text = current
            showNameField.textColor = .label
            return true
        }
        do {
            try LocalAlbumStore.shared.rename(id: id, to: trimmed)
            openShowName = trimmed
            showNameField.text = trimmed
            showNameField.textColor = .label
            return true
        } catch {
            if revertOnFailure {
                showNameField.text = current
                showNameField.textColor = .label
            }
            return false
        }
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        guard textField === showNameField else { return true }
        guard commitShowName(revertOnFailure: false) else { return false }
        textField.resignFirstResponder()
        return true
    }

    func textFieldDidEndEditing(_ textField: UITextField) {
        guard textField === showNameField else { return }
        commitShowName(revertOnFailure: true)
    }

    // MARK: - Show Sharing

    private func configureShowSharingCell(
        _ cell: UITableViewCell,
        config: inout UIListContentConfiguration,
        row: Int
    ) {
        cell.accessoryType = .none
        switch showSharingRows[row] {
        case .shareThisShow:
            config.text = "Share this show"
            config.image = UIImage(systemName: "person.crop.circle.badge.plus")
        case .exportMedia:
            config.text = "Export media"
            config.image = UIImage(systemName: "square.and.arrow.up")
        case .downloadOffline:
            guard let id = openShowId else { break }
            let offline = Self.offlineRow(forShowId: id)
            config.text = offline.title
            config.secondaryText = offline.subtitle
            config.image = UIImage(systemName: offline.systemImage)
            cell.selectionStyle = offline.canDownload ? .default : .none
            if !offline.canDownload {
                config.textProperties.color = .secondaryLabel
            }
        case .enterShareCode:
            config.text = "Enter Code"
            config.image = UIImage(systemName: "person.2.badge.key")
        }
    }

    private func handleShowSharingRow(_ row: Int) {
        switch showSharingRows[row] {
        case .shareThisShow: onShareShow?()
        case .exportMedia: onExportShowMedia?()
        case .downloadOffline:
            guard let id = openShowId, Self.offlineRow(forShowId: id).canDownload else { return }
            onDownloadShowOffline?()
        case .enterShareCode: onEnterShareCode?()
        }
    }

    // MARK: - Summaries / Navigation

    private func displayModeSummary() -> String {
        let orientation = ExternalOutputSettings.orientation
        guard ExternalOutputSettings.isVerticalMode else {
            if let custom = ExternalOutputSettings.activeCustomSize {
                return "\(orientation.rawValue) · \(custom.displayLabel)"
            }
            if let signal = ExternalOutputSettings.connectedScreenSignal, signal.oddShape != nil {
                return "\(orientation.rawValue) · Screen \(signal.current.label)"
            }
            return orientation.rawValue
        }
        return "\(orientation.rawValue) · \(ExternalOutputSettings.rotationDirection.rawValue)"
    }

    private func eclipseTVSummary() -> String {
        switch connectionState {
        case .connected: return "Linked"
        case .disconnected: return "Connecting…"
        case .paused: return "Not linked"
        }
    }

    private func pushEclipseTV() {
        let detail = SettingsEclipseTVViewController()
        detail.connectionState = connectionState
        detail.onLibrariesChanged = onLibrariesChanged
        detail.onSyncPreferenceChanged = onSyncPreferenceChanged
        detail.onConnect = { [weak self] in
            self?.onConnect?()
        }
        detail.onStopConnecting = { [weak self] in
            self?.onStopConnecting?()
        }
        detail.onSelectTV = onSelectTV
        navigationController?.pushViewController(detail, animated: true)
    }

    private func presentMacRemote() {
        MacRemoteLauncher.open(from: self)
    }

    /// Camera Mode replaces the old Send Camera form (same full-screen camera).
    private func presentPhoneCameraSend() {
        iPhoneMainViewController.current?.presentCameraMode()
    }

    private func pushGettingStarted() {
        navigationController?.pushViewController(
            GettingStartedViewController(), animated: true
        )
    }
}
