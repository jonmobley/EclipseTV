//
//  ScreensViewController.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// Settings → Eclipse Screens: every connected screen with what it is showing.
///
/// Tapping a screen opens its remote; the bell sends a notification to all of
/// them. While the copy is locked the page asks for its passcode instead.
/// Offered in debug and TestFlight builds only (`ScreensConfig.isOffered`).
final class ScreensViewController: UITableViewController, UITextFieldDelegate {

    enum State: Equatable {
        case loading
        /// The copy wants its passcode. `message` says why the last try failed.
        case locked(message: String?)
        case loaded([ScreenSummary])
        case failed(String)
    }

    /// How often the list is fetched again while the page is showing.
    static let refreshInterval: TimeInterval = 5

    private(set) var state: State = .loading
    /// Builds the client for each call. Tests swap in one with a stub session.
    var makeClient: () -> ScreensClient = { ScreensClient.current() }
    /// Saves or forgets the passcode. Tests swap in a no-op.
    var savePasscode: (String?) -> Void = { ScreensConfig.passcode = $0 }
    /// Whether a passcode is saved (decides if "Forget Passcode" is offered).
    var hasPasscode: () -> Bool = { ScreensConfig.passcode != nil }

    private let passcodeField = UITextField()
    private var refreshTimer: Timer?
    private var isConnecting = false

    init() {
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) { nil }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Screens"
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "screen")
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "plain")
        tableView.keyboardDismissMode = .interactive
        let refresh = UIRefreshControl()
        refresh.addTarget(self, action: #selector(pulledToRefresh), for: .valueChanged)
        refreshControl = refresh
        configurePasscodeField()
        updateBarButtons()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reload()
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(
            withTimeInterval: Self.refreshInterval, repeats: true
        ) { [weak self] _ in
            Task { @MainActor in self?.refreshIfListed() }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        refreshTimer?.invalidate()
        refreshTimer = nil
    }

    private func configurePasscodeField() {
        passcodeField.placeholder = "Passcode"
        passcodeField.isSecureTextEntry = true
        passcodeField.textContentType = .password
        passcodeField.autocapitalizationType = .none
        passcodeField.autocorrectionType = .no
        passcodeField.returnKeyType = .go
        passcodeField.clearButtonMode = .whileEditing
        passcodeField.font = .preferredFont(forTextStyle: .body)
        passcodeField.adjustsFontForContentSizeCategory = true
        passcodeField.accessibilityIdentifier = "screens.passcode"
        passcodeField.delegate = self
    }

    // MARK: - Loading

    /// Fetches the list and shows it (or why it could not be fetched).
    func reload() {
        Task { @MainActor [weak self] in await self?.load() }
    }

    func load() async {
        let client = makeClient()
        do {
            apply(.loaded(try await client.screens()))
        } catch ScreensError.locked {
            // A saved passcode that stopped working is forgotten, so the page asks again.
            let hadPasscode = client.passcode?.isEmpty == false
            if hadPasscode { savePasscode(nil) }
            if case .locked = state, !hadPasscode {
                refreshControl?.endRefreshing()
                return
            }
            apply(.locked(message: hadPasscode ? "The passcode has changed. Type the new one." : nil))
        } catch let error as ScreensError {
            // A list already on screen stays while a refresh fails; it says so when next it loads.
            if case .loaded = state { return }
            apply(.failed(error.message))
        } catch {
            // Cancelled: nothing to show.
        }
        refreshControl?.endRefreshing()
    }

    private func refreshIfListed() {
        guard case .loaded = state else { return }
        reload()
    }

    private func apply(_ newState: State) {
        refreshControl?.endRefreshing()
        guard newState != state else { return }
        state = newState
        guard isViewLoaded else { return }
        updateBarButtons()
        tableView.reloadData()
    }

    @objc private func pulledToRefresh() {
        reload()
    }

    // MARK: - Bar buttons

    private var screens: [ScreenSummary] {
        if case .loaded(let screens) = state { return screens }
        return []
    }

    /// What the bar buttons depend on. They are rebuilt only when this changes,
    /// so the 5-second refresh does not close an open menu.
    private var barButtonsShown: [Bool]?

    private func updateBarButtons() {
        var isListed = false
        if case .loaded = state { isListed = true }
        let wanted = [!screens.isEmpty, isListed && hasPasscode()]
        guard wanted != barButtonsShown else { return }
        barButtonsShown = wanted
        var items: [UIBarButtonItem] = []
        if !screens.isEmpty {
            let bell = UIBarButtonItem(
                image: UIImage(systemName: "megaphone"), style: .plain,
                target: self, action: #selector(notifyAllTapped))
            bell.accessibilityLabel = "Notify"
            bell.accessibilityIdentifier = "screens.notifyAll"
            items.append(bell)
        }
        if hasPasscode(), case .loaded = state {
            let forget = UIAction(
                title: "Forget Passcode", image: UIImage(systemName: "lock"),
                attributes: .destructive
            ) { [weak self] _ in self?.forgetPasscode() }
            let more = UIBarButtonItem(
                image: UIImage(systemName: "ellipsis.circle"), menu: UIMenu(children: [forget]))
            more.accessibilityLabel = "More"
            items.append(more)
        }
        navigationItem.rightBarButtonItems = items
    }

    @objc private func notifyAllTapped() {
        let notify = ScreenNotifyViewController(target: .all(screens), client: makeClient())
        notify.onChanged = { [weak self] in self?.reload() }
        present(ScreenNotifyViewController.wrapped(notify), animated: true)
    }

    private func forgetPasscode() {
        savePasscode(nil)
        passcodeField.text = nil
        apply(.locked(message: nil))
    }

    // MARK: - Passcode

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        connect()
        return false
    }

    /// Tries the typed passcode; a right one is saved on this device.
    func connect() {
        let typed = (passcodeField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty, !isConnecting else { return }
        isConnecting = true
        var client = makeClient()
        client = ScreensClient(baseURL: client.baseURL, passcode: typed, session: client.session)
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.isConnecting = false }
            do {
                let screens = try await client.screens()
                self.savePasscode(typed)
                self.passcodeField.text = nil
                self.passcodeField.resignFirstResponder()
                self.apply(.loaded(screens))
            } catch let error as ScreensError {
                // Start over with an empty box and the keyboard still up.
                self.passcodeField.text = nil
                self.apply(.locked(message: error.message))
                self.passcodeField.becomeFirstResponder()
            } catch {}
        }
    }

    // MARK: - Table

    override func numberOfSections(in tableView: UITableView) -> Int { 1 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch state {
        case .loading: return 0
        case .locked: return 2
        case .loaded(let screens): return screens.count
        case .failed: return 1
        }
    }

    override func tableView(
        _ tableView: UITableView, titleForFooterInSection section: Int
    ) -> String? {
        let host = makeClient().baseURL.host ?? "screens.eclipseapp.com"
        switch state {
        case .loading:
            return "Loading…"
        case .locked(let message):
            let intro = "Eclipse Screens is in private testing. Type the passcode for \(host)."
            return message.map { "\($0)\n\n\(intro)" } ?? intro
        case .loaded(let screens):
            return screens.isEmpty
                ? "No screens yet. Connect one at \(host)."
                : "Tap a screen for its remote. Add screens and playlists at \(host)."
        case .failed(let message):
            return message
        }
    }

    override func tableView(
        _ tableView: UITableView, cellForRowAt indexPath: IndexPath
    ) -> UITableViewCell {
        switch state {
        case .loaded(let screens):
            let cell = tableView.dequeueReusableCell(withIdentifier: "screen", for: indexPath)
            let screen = screens[indexPath.row]
            let client = makeClient()
            cell.configureScreensRow(
                title: screen.name,
                detail: ScreensText.status(screen),
                stillURL: screen.nowPlaying?.stillPath.flatMap(client.fileURL(path:)),
                placeholderSymbol: screen.online ? "tv" : "tv.slash")
            cell.accessoryType = .disclosureIndicator
            cell.accessibilityIdentifier = "screens.row.\(screen.name)"
            return cell
        case .locked where indexPath.row == 0:
            let cell = tableView.dequeueReusableCell(withIdentifier: "plain", for: indexPath)
            cell.contentConfiguration = nil
            cell.selectionStyle = .none
            cell.accessoryType = .none
            if passcodeField.superview !== cell.contentView {
                passcodeField.removeFromSuperview()
                passcodeField.translatesAutoresizingMaskIntoConstraints = false
                cell.contentView.addSubview(passcodeField)
                let margins = cell.contentView.layoutMarginsGuide
                NSLayoutConstraint.activate([
                    passcodeField.leadingAnchor.constraint(equalTo: margins.leadingAnchor),
                    passcodeField.trailingAnchor.constraint(equalTo: margins.trailingAnchor),
                    passcodeField.topAnchor.constraint(equalTo: cell.contentView.topAnchor),
                    passcodeField.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor),
                    passcodeField.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
                ])
            }
            return cell
        default:
            let cell = tableView.dequeueReusableCell(withIdentifier: "plain", for: indexPath)
            if passcodeField.superview === cell.contentView { passcodeField.removeFromSuperview() }
            var config = cell.defaultContentConfiguration()
            config.text = state == .loading || isLocked ? "Connect" : "Try Again"
            config.textProperties.color = .tintColor
            cell.contentConfiguration = config
            cell.selectionStyle = .default
            cell.accessoryType = .none
            cell.accessibilityIdentifier = isLocked ? "screens.connect" : "screens.tryAgain"
            cell.accessibilityTraits = .button
            return cell
        }
    }

    private var isLocked: Bool {
        if case .locked = state { return true }
        return false
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch state {
        case .loaded(let screens):
            let remote = ScreenRemoteViewController(screen: screens[indexPath.row], client: makeClient())
            navigationController?.pushViewController(remote, animated: true)
        case .locked:
            if indexPath.row == 1 { connect() }
        case .failed:
            apply(.loading)
            reload()
        case .loading:
            break
        }
    }
}
