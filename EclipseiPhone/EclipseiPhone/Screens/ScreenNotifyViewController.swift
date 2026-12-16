//
//  ScreenNotifyViewController.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// Notify: puts a short message at the top right of one TV or all of them,
/// over whatever plays. Messages saved on the website can be sent with one tap.
final class ScreenNotifyViewController: UITableViewController, UITextFieldDelegate {

    /// Who gets the message.
    enum Target: Equatable {
        case one(ScreenSummary)
        case all([ScreenSummary])

        /// The ids to send, or nil for "all".
        var screenIds: [String]? {
            if case .one(let screen) = self { return [screen.id] }
            return nil
        }

        var screens: [ScreenSummary] {
            switch self {
            case .one(let screen): return [screen]
            case .all(let screens): return screens
            }
        }

        var title: String {
            switch self {
            case .one(let screen): return "Notify \(screen.name)"
            case .all: return "Notify All Screens"
            }
        }

        /// The notification that is up on these screens now, if any.
        var currentNotice: ScreensNotice? {
            screens.lazy.compactMap(\.notice).first
        }
    }

    private enum Section: Int, CaseIterable {
        case message, duration, saved, clear
    }

    let target: Target
    private let client: ScreensClient
    /// Called after a message was sent or cleared.
    var onChanged: (() -> Void)?

    private(set) var duration: ScreensNoticeDuration = .oneMinute
    private(set) var savedMessages: [ScreensSavedMessage] = []
    private(set) var errorMessage: String?
    private var isSending = false
    private let messageField = UITextField()

    init(target: Target, client: ScreensClient) {
        self.target = target
        self.client = client
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) { nil }

    /// The page in its own navigation bar, as a sheet.
    static func wrapped(_ notify: ScreenNotifyViewController) -> UINavigationController {
        let nav = UINavigationController(rootViewController: notify)
        nav.modalPresentationStyle = .formSheet
        return nav
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        title = target.title
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "message")
        tableView.keyboardDismissMode = .interactive
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .cancel, target: self, action: #selector(cancelTapped))
        let send = UIBarButtonItem(
            title: "Send", style: .done, target: self, action: #selector(sendTapped))
        send.accessibilityIdentifier = "screens.notify.send"
        navigationItem.rightBarButtonItem = send

        messageField.placeholder = "5th Grade: please go to the main room"
        messageField.font = .preferredFont(forTextStyle: .body)
        messageField.adjustsFontForContentSizeCategory = true
        messageField.returnKeyType = .send
        messageField.clearButtonMode = .whileEditing
        messageField.autocapitalizationType = .sentences
        messageField.accessibilityIdentifier = "screens.notify.message"
        messageField.delegate = self
        messageField.addTarget(self, action: #selector(messageChanged), for: .editingChanged)
        updateSendButton()

        Task { @MainActor [weak self] in
            guard let self, let messages = try? await self.client.savedMessages() else { return }
            self.savedMessages = messages
            self.tableView.reloadData()
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        messageField.becomeFirstResponder()
    }

    // MARK: - Sending

    private var typedText: String {
        ScreensText.cleanNotice(messageField.text ?? "")
    }

    private func updateSendButton() {
        navigationItem.rightBarButtonItem?.isEnabled = !typedText.isEmpty && !isSending
    }

    @objc private func messageChanged() {
        updateSendButton()
    }

    func textField(
        _ textField: UITextField, shouldChangeCharactersIn range: NSRange,
        replacementString string: String
    ) -> Bool {
        let current = textField.text ?? ""
        guard let swiftRange = Range(range, in: current) else { return false }
        return current.replacingCharacters(in: swiftRange, with: string).count
            <= ScreensText.maxNoticeLength
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        sendTapped()
        return false
    }

    @objc private func cancelTapped() {
        dismiss(animated: true)
    }

    @objc private func sendTapped() {
        send(typedText)
    }

    /// Sends `text` to the target and closes the sheet when the server took it.
    func send(_ text: String) {
        guard !text.isEmpty, !isSending else { return }
        run { [client, target, duration] in
            try await client.notify(text: text, screenIds: target.screenIds, duration: duration)
        }
    }

    private func clear() {
        guard !isSending else { return }
        run { [client, target] in
            try await client.clearNotice(screenIds: target.screenIds)
        }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        isSending = true
        updateSendButton()
        Task { @MainActor [weak self] in
            do {
                try await work()
                self?.onChanged?()
                self?.dismiss(animated: true)
            } catch let error as ScreensError {
                self?.showError(error.message)
            } catch {
                self?.showError(nil)
            }
        }
    }

    private func showError(_ message: String?) {
        isSending = false
        errorMessage = message
        updateSendButton()
        tableView.reloadData()
    }

    // MARK: - Table

    private var visibleSections: [Section] {
        var sections: [Section] = [.message, .duration]
        if !savedMessages.isEmpty { sections.append(.saved) }
        if target.currentNotice != nil { sections.append(.clear) }
        return sections
    }

    override func numberOfSections(in tableView: UITableView) -> Int {
        visibleSections.count
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch visibleSections[section] {
        case .message, .clear: return 1
        case .duration: return ScreensNoticeDuration.allCases.count
        case .saved: return savedMessages.count
        }
    }

    override func tableView(
        _ tableView: UITableView, titleForHeaderInSection section: Int
    ) -> String? {
        switch visibleSections[section] {
        case .message: return "Message"
        case .duration: return "Show For"
        case .saved: return "Saved Messages"
        case .clear: return nil
        }
    }

    override func tableView(
        _ tableView: UITableView, titleForFooterInSection section: Int
    ) -> String? {
        switch visibleSections[section] {
        case .message:
            return errorMessage
                ?? "Shows at the top right of the TV, over whatever is playing, with a chime."
        case .saved:
            return "Tap one to send it now. Write and change these on the website."
        case .clear:
            return target.currentNotice.map { "Showing now: “\($0.text)”" }
        case .duration:
            return nil
        }
    }

    override func tableView(
        _ tableView: UITableView, cellForRowAt indexPath: IndexPath
    ) -> UITableViewCell {
        if visibleSections[indexPath.section] == .message {
            return messageCell(for: indexPath)
        }
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        cell.accessoryType = .none
        cell.selectionStyle = .default
        cell.accessibilityIdentifier = nil
        var config = cell.defaultContentConfiguration()
        switch visibleSections[indexPath.section] {
        case .message:
            break
        case .duration:
            let choice = ScreensNoticeDuration.allCases[indexPath.row]
            config.text = choice.title
            cell.accessoryType = choice == duration ? .checkmark : .none
        case .saved:
            config.text = savedMessages[indexPath.row].text
            config.image = UIImage(systemName: "paperplane")
            cell.accessibilityIdentifier = "screens.notify.saved.\(indexPath.row)"
        case .clear:
            config.text = "Clear Notification"
            config.textProperties.color = .systemRed
            cell.accessibilityIdentifier = "screens.notify.clear"
        }
        cell.contentConfiguration = config
        return cell
    }

    /// The row that holds the text field. It has its own reuse name, so the field is added once.
    private func messageCell(for indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "message", for: indexPath)
        cell.selectionStyle = .none
        guard messageField.superview !== cell.contentView else { return cell }
        messageField.removeFromSuperview()
        messageField.translatesAutoresizingMaskIntoConstraints = false
        cell.contentView.addSubview(messageField)
        let margins = cell.contentView.layoutMarginsGuide
        NSLayoutConstraint.activate([
            messageField.leadingAnchor.constraint(equalTo: margins.leadingAnchor),
            messageField.trailingAnchor.constraint(equalTo: margins.trailingAnchor),
            messageField.topAnchor.constraint(equalTo: cell.contentView.topAnchor),
            messageField.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor),
            messageField.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
        ])
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch visibleSections[indexPath.section] {
        case .message:
            break
        case .duration:
            duration = ScreensNoticeDuration.allCases[indexPath.row]
            tableView.reloadSections(IndexSet(integer: indexPath.section), with: .none)
        case .saved:
            send(savedMessages[indexPath.row].text)
        case .clear:
            clear()
        }
    }
}
