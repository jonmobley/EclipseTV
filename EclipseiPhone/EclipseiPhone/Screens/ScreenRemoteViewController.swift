//
//  ScreenRemoteViewController.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// The remote for one Eclipse Screens box: the same buttons as the remote that
/// came with it, Blackout, and the screen's published Menu as "play this now" rows.
///
/// While the page is showing it tells the server "still open" every 2 seconds,
/// which makes the box ask for presses often; a press then acts within a second.
final class ScreenRemoteViewController: UITableViewController {

    /// How often this says "still open", which also answers whether the box is listening.
    static let keepOpenInterval: TimeInterval = 2

    private(set) var screen: ScreenSummary
    private(set) var menuItems: [ScreenDetail.Program.Item] = []
    /// The box is asking for presses: buttons act within a second.
    private(set) var isReady = false
    private(set) var errorMessage: String?

    private let client: ScreensClient
    private var keepOpenTimer: Timer?

    private let statusLabel = UILabel()
    private let errorLabel = UILabel()
    private var keyButtons: [UIButton] = []
    private let blackoutButton = UIButton(configuration: .gray())

    init(screen: ScreenSummary, client: ScreensClient) {
        self.screen = screen
        self.client = client
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) { nil }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        title = screen.name
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "item")
        tableView.tableHeaderView = makeHeader()
        let bell = UIBarButtonItem(
            image: UIImage(systemName: "megaphone"), style: .plain,
            target: self, action: #selector(notifyTapped))
        bell.accessibilityLabel = "Notify"
        bell.accessibilityIdentifier = "screens.notify"
        navigationItem.rightBarButtonItem = bell
        updateControls()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        tick()
        keepOpenTimer?.invalidate()
        keepOpenTimer = Timer.scheduledTimer(
            withTimeInterval: Self.keepOpenInterval, repeats: true
        ) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        keepOpenTimer?.invalidate()
        keepOpenTimer = nil
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        sizeHeaderToFit()
    }

    // MARK: - Talking to the box

    /// Whether the buttons can do anything right now.
    var isWorking: Bool { screen.online && isReady }

    /// "Still open", and a fresh look at what the screen is showing.
    private func tick() {
        Task { @MainActor [weak self] in
            await self?.send(nil)
            await self?.refresh()
        }
    }

    /// Sends a press (or "still open" for nil) and notes whether the box is listening.
    func send(_ command: ScreensRemoteCommand?) async {
        do {
            isReady = try await client.remote(screenId: screen.id, command: command)
            errorMessage = nil
        } catch let error as ScreensError {
            errorMessage = error.message
            if error == .offline { isReady = false }
        } catch {}
        updateControls()
    }

    /// Fetches the screen again: what it shows and its published Menu.
    func refresh() async {
        guard let detail = try? await client.screen(id: screen.id) else { return }
        let itemsChanged = detail.menuItems != menuItems
        let playingChanged = playingFileId(detail.summary) != playingFileId(screen)
        screen = detail.summary
        menuItems = detail.menuItems
        title = screen.name
        updateControls()
        if itemsChanged || playingChanged { tableView.reloadData() }
    }

    private func press(_ command: ScreensRemoteCommand) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        Task { @MainActor [weak self] in
            await self?.send(command)
            // The press has probably changed what the screen shows: look twice, soon.
            for wait in [0.7, 0.9] {
                try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                await self?.refresh()
            }
        }
    }

    private func playingFileId(_ screen: ScreenSummary) -> String? {
        screen.showing == .playing ? screen.nowPlaying?.id : nil
    }

    // MARK: - Header (status, keys, Blackout)

    private static let keys: [(command: ScreensRemoteCommand, symbol: String?, label: String)] = [
        (.up, "chevron.up", "Up"),
        (.previous, "chevron.left", "Left"),
        (.pause, nil, "OK"),
        (.next, "chevron.right", "Right"),
        (.down, "chevron.down", "Down"),
        (.back, nil, "Back"),
    ]

    private func makeHeader() -> UIView {
        statusLabel.font = .preferredFont(forTextStyle: .body)
        statusLabel.adjustsFontForContentSizeCategory = true
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        statusLabel.accessibilityIdentifier = "screens.remote.status"

        errorLabel.font = .preferredFont(forTextStyle: .footnote)
        errorLabel.adjustsFontForContentSizeCategory = true
        errorLabel.textColor = .systemRed
        errorLabel.textAlignment = .center
        errorLabel.numberOfLines = 0

        keyButtons = Self.keys.enumerated().map { index, key in
            var config: UIButton.Configuration = key.command == .pause ? .filled() : .gray()
            config.cornerStyle = .capsule
            if let symbol = key.symbol {
                config.image = UIImage(
                    systemName: symbol,
                    withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .semibold))
            } else {
                config.attributedTitle = AttributedString(
                    key.label,
                    attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 20, weight: .semibold)]))
            }
            let button = UIButton(configuration: config)
            button.tag = index
            button.accessibilityLabel = key.label
            button.accessibilityIdentifier = "screens.remote.\(key.label.lowercased())"
            button.addTarget(self, action: #selector(keyTapped(_:)), for: .touchUpInside)
            if key.command != .back {
                button.widthAnchor.constraint(equalToConstant: 76).isActive = true
                button.heightAnchor.constraint(equalToConstant: 76).isActive = true
            } else {
                button.heightAnchor.constraint(greaterThanOrEqualToConstant: 50).isActive = true
                button.widthAnchor.constraint(greaterThanOrEqualToConstant: 140).isActive = true
            }
            return button
        }
        func row(_ views: [UIView]) -> UIStackView {
            let stack = UIStackView(arrangedSubviews: views)
            stack.axis = .horizontal
            stack.spacing = 12
            return stack
        }
        let pad = UIStackView(arrangedSubviews: [
            row([keyButtons[0]]),
            row([keyButtons[1], keyButtons[2], keyButtons[3]]),
            row([keyButtons[4]]),
        ])
        pad.axis = .vertical
        pad.alignment = .center
        pad.spacing = 12

        var blackout = UIButton.Configuration.gray()
        blackout.cornerStyle = .capsule
        blackout.image = UIImage(systemName: "moon.fill")
        blackout.imagePadding = 6
        blackoutButton.configuration = blackout
        blackoutButton.accessibilityIdentifier = "screens.remote.blackout"
        blackoutButton.addTarget(self, action: #selector(blackoutTapped), for: .touchUpInside)
        blackoutButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true

        let stack = UIStackView(arrangedSubviews: [
            statusLabel, pad, keyButtons[5], blackoutButton, errorLabel,
        ])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 18
        stack.setCustomSpacing(22, after: statusLabel)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let header = UIView()
        header.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: header.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: header.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: header.layoutMarginsGuide.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: header.bottomAnchor, constant: -12),
            statusLabel.widthAnchor.constraint(equalTo: stack.widthAnchor),
            errorLabel.widthAnchor.constraint(equalTo: stack.widthAnchor),
        ])
        return header
    }

    private func sizeHeaderToFit() {
        guard let header = tableView.tableHeaderView else { return }
        let size = header.systemLayoutSizeFitting(
            CGSize(width: tableView.bounds.width, height: 0),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel)
        guard abs(header.frame.height - size.height) > 0.5
                || header.frame.width != tableView.bounds.width else { return }
        header.frame.size = CGSize(width: tableView.bounds.width, height: size.height)
        tableView.tableHeaderView = header
    }

    private func updateControls() {
        guard isViewLoaded else { return }
        statusLabel.text = ScreensText.remoteStatus(screen, ready: isReady)
        statusLabel.textColor = screen.online ? .secondaryLabel : .systemOrange
        errorLabel.text = errorMessage
        errorLabel.isHidden = errorMessage == nil
        keyButtons.forEach { $0.isEnabled = isWorking }
        blackoutButton.isEnabled = isWorking
        let blackedOut = screen.showing == .blackout
        blackoutButton.configuration?.title = blackedOut ? "End Blackout" : "Blackout"
        blackoutButton.configuration?.baseForegroundColor = blackedOut ? .systemOrange : nil
        view.setNeedsLayout()
    }

    @objc private func keyTapped(_ sender: UIButton) {
        press(Self.keys[sender.tag].command)
    }

    @objc private func blackoutTapped() {
        press(.blackout)
    }

    @objc private func notifyTapped() {
        let notify = ScreenNotifyViewController(target: .one(screen), client: client)
        notify.onChanged = { [weak self] in
            Task { @MainActor in await self?.refresh() }
        }
        present(ScreenNotifyViewController.wrapped(notify), animated: true)
    }

    // MARK: - Play now

    override func numberOfSections(in tableView: UITableView) -> Int { 1 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        menuItems.count
    }

    override func tableView(
        _ tableView: UITableView, titleForHeaderInSection section: Int
    ) -> String? {
        menuItems.isEmpty ? nil : "Play Now"
    }

    override func tableView(
        _ tableView: UITableView, titleForFooterInSection section: Int
    ) -> String? {
        menuItems.isEmpty
            ? "Works like the remote that came with the box. OK plays or pauses."
            : "Tap something to play it now. The buttons work like the remote that came with the box."
    }

    override func tableView(
        _ tableView: UITableView, cellForRowAt indexPath: IndexPath
    ) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "item", for: indexPath)
        let item = menuItems[indexPath.row]
        let isPlaying = item.id == playingFileId(screen)
        cell.configureScreensRow(
            title: item.name,
            detail: isPlaying ? "Playing" : nil,
            stillURL: item.media.stillPath.flatMap(client.fileURL(path:)),
            placeholderSymbol: item.kind == "video" ? "film" : "photo")
        cell.accessoryType = isPlaying ? .checkmark : .none
        cell.accessibilityLabel = "Play \(item.name)"
        cell.accessibilityIdentifier = "screens.remote.play.\(item.name)"
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard isWorking else { return }
        press(.play(fileId: menuItems[indexPath.row].id))
    }
}
