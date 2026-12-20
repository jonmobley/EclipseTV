//
//  AddWebsiteViewController.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// Compose-first Website add: URL + Title, with History suggestions as you type.
///
/// As `.webVideo` it is the "Web Video" entry of the + menu: same sheet, but it only
/// takes links that play as video (YouTube, Vimeo, a video file) and offers to paste one.
final class AddWebsiteViewController: UITableViewController, UITextFieldDelegate {

    /// What the sheet adds. A web video is still a website card; the kind only
    /// changes the words and which links Add accepts.
    enum Kind: Equatable {
        case website
        case webVideo
    }

    let kind: Kind
    /// When set, Add / a suggestion joins this Show as a card.
    private let targetShowId: UUID?
    /// Fired after a successful add, once the compose sheet has dismissed.
    var onAdded: ((UUID) -> Void)?

    private let urlField = UITextField()
    private let titleField = UITextField()
    private var suggestions: [WebPage] = []
    private var addButton: UIBarButtonItem!
    /// Last video-link footer string; avoids reloading fields (and stealing focus).
    private var lastVideoFooterHint: String?
    /// Whether the Paste Link row is showing; reloaded only when this changes.
    private var showsPasteRow = false

    private enum Section: Int, CaseIterable {
        case fields
        case paste
        case suggestions
    }

    private enum FieldRow: Int, CaseIterable {
        case url
        case title
    }

    // MARK: - Lifecycle

    /// - Parameters:
    ///   - targetShowId: Show that receives the card, or `nil` for History only.
    ///   - kind: `.webVideo` for the + menu's Web Video entry.
    init(targetShowId: UUID? = nil, kind: Kind = .website) {
        self.targetShowId = targetShowId
        self.kind = kind
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = kind == .webVideo ? "Add Web Video" : "Add Website"
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "field")
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "paste")
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "suggestion")
        tableView.keyboardDismissMode = .interactive

        navigationItem.leftBarButtonItem = UIBarButtonItem(
            systemItem: .cancel,
            primaryAction: UIAction { [weak self] _ in
                self?.dismiss(animated: true)
            }
        )
        addButton = UIBarButtonItem(
            title: "Add",
            style: .done,
            target: self,
            action: #selector(addTapped)
        )
        if kind == .webVideo {
            // History lists every saved site; the video sheet lists its own below.
            navigationItem.rightBarButtonItems = [addButton]
        } else {
            // Trailing-most first: Add, then History.
            navigationItem.rightBarButtonItems = [
                addButton,
                UIBarButtonItem(
                    title: "History",
                    style: .plain,
                    target: self,
                    action: #selector(historyTapped)
                )
            ]
        }

        configure(
            urlField,
            placeholder: kind == .webVideo ? "YouTube or Vimeo link" : "example.com",
            url: true
        )
        configure(titleField, placeholder: "Title (optional)", url: false)
        urlField.becomeFirstResponder()
        showsPasteRow = wantsPasteRow()
        lastVideoFooterHint = fieldsFooter()
        refreshSuggestions()
        updateAddEnabled()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if !urlField.isFirstResponder {
            urlField.becomeFirstResponder()
        }
    }

    // MARK: - Actions

    @objc private func addTapped() {
        commit(title: titleField.text ?? "", urlString: urlField.text ?? "")
    }

    @objc private func historyTapped() {
        if let nav = navigationController,
           let existing = nav.viewControllers
            .compactMap({ $0 as? WebPagesViewController }).last {
            nav.popToViewController(existing, animated: true)
            return
        }
        let history = WebPagesViewController(targetShowId: targetShowId)
        history.onAdded = onAdded
        navigationController?.pushViewController(history, animated: true)
    }

    @objc private func fieldEditingChanged() {
        refreshSuggestions()
        updateAddEnabled()
        refreshVideoFooterHintIfNeeded()
        refreshPasteRowIfNeeded()
    }

    /// Reloads the fields section only when its footer text changes.
    private func refreshVideoFooterHintIfNeeded() {
        let hint = fieldsFooter()
        guard hint != lastVideoFooterHint else { return }
        lastVideoFooterHint = hint
        tableView.reloadSections(
            IndexSet(integer: Section.fields.rawValue), with: .none
        )
        // Keep typing in the URL field after the footer swap.
        if !urlField.isFirstResponder {
            urlField.becomeFirstResponder()
        }
    }

    /// Paste Link shows on the video sheet while the link field is empty and the
    /// clipboard holds something. Asking whether it holds something shows no prompt;
    /// reading it (on tap) is when iOS may ask to allow the paste.
    private func wantsPasteRow() -> Bool {
        guard kind == .webVideo else { return false }
        let typed = (urlField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard typed.isEmpty else { return false }
        return UIPasteboard.general.hasURLs || UIPasteboard.general.hasStrings
    }

    private func refreshPasteRowIfNeeded() {
        let wants = wantsPasteRow()
        guard wants != showsPasteRow else { return }
        showsPasteRow = wants
        tableView.reloadSections(IndexSet(integer: Section.paste.rawValue), with: .none)
    }

    private func pasteLink() {
        let board = UIPasteboard.general
        let text = board.url?.absoluteString ?? board.string ?? ""
        let link = Self.firstLink(in: text)
        guard !link.isEmpty else { return }
        urlField.text = link
        fieldEditingChanged()
    }

    /// The first web address in pasted text ("Watch this: https://… !"), or the text
    /// itself, trimmed, when it holds none. Share sheets often copy a sentence.
    static func firstLink(in text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let detector = try? NSDataDetector(
            types: NSTextCheckingResult.CheckingType.link.rawValue
        )
        let range = NSRange(trimmed.startIndex..., in: trimmed)
        if let match = detector?.firstMatch(in: trimmed, options: [], range: range),
           let url = match.url,
           let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
           let found = Range(match.range, in: trimmed) {
            // As written, not the detector's URL: it puts http:// on a bare
            // "youtu.be/…", which the https-only rule would then refuse.
            return String(trimmed[found])
        }
        return trimmed
    }

    /// The video a typed link would play, or `nil` when it is an ordinary page or
    /// not a usable address.
    static func videoLink(from raw: String) -> WebVideoLink? {
        guard let normalized = try? WebPageStore.normalizedHTTPSURL(from: raw) else {
            return nil
        }
        return WebVideoLink(url: normalized)
    }

    private func commit(title: String, urlString: String) {
        if kind == .webVideo,
           (try? WebPageStore.normalizedHTTPSURL(from: urlString)) != nil,
           Self.videoLink(from: urlString) == nil {
            confirmAddingAsWebsite(title: title, urlString: urlString)
            return
        }
        save(title: title, urlString: urlString)
    }

    /// A good address that is not a video: say so, and offer the website card
    /// instead of leaving the person to start over from the + menu.
    private func confirmAddingAsWebsite(title: String, urlString: String) {
        let alert = UIAlertController(
            title: "Not a Video Link",
            message: Self.notAVideoMessage,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Add as Website", style: .default) {
            [weak self] _ in
            self?.save(title: title, urlString: urlString)
        })
        present(alert, animated: true)
    }

    static let notAVideoMessage =
        "Eclipse plays YouTube and Vimeo links, and links to a video file "
        + "(.mp4, .mov, .m3u8). You can add this one as a website instead."

    private func save(title: String, urlString: String) {
        do {
            let page = try WebPageStore.shared.addOrReuse(
                title: title,
                urlString: urlString
            )
            addPageToShowIfNeeded(page)
        } catch {
            let alert = UIAlertController(
                title: kind == .webVideo
                    ? "Couldn't Add Web Video" : "Couldn't Add Website",
                message: error.localizedDescription,
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            present(alert, animated: true)
        }
    }

    private func selectSuggestion(_ page: WebPage) {
        WebPageStore.shared.touch(page.id)
        addPageToShowIfNeeded(page)
    }

    /// Adds `page` to the target Show, confirming when it is already a member.
    private func addPageToShowIfNeeded(_ page: WebPage) {
        guard let showId = targetShowId else {
            finishAdding(page)
            return
        }
        let itemId = page.id.uuidString
        let members = Set(LocalAlbumStore.shared.album(id: showId)?.itemIds ?? [])
        let proceed = { [weak self] in
            LocalAlbumStore.shared.add(itemId: itemId, toAlbumId: showId)
            self?.finishAdding(page)
        }
        if members.contains(itemId) {
            AlreadyInShowAlert.present(from: self, onContinue: proceed)
            return
        }
        proceed()
    }

    // MARK: - Table

    override func numberOfSections(in tableView: UITableView) -> Int {
        Section.allCases.count
    }

    override func tableView(
        _ tableView: UITableView,
        numberOfRowsInSection section: Int
    ) -> Int {
        switch Section(rawValue: section) {
        case .fields: return FieldRow.allCases.count
        case .paste: return showsPasteRow ? 1 : 0
        case .suggestions: return suggestions.count
        case .none: return 0
        }
    }

    override func tableView(
        _ tableView: UITableView,
        titleForHeaderInSection section: Int
    ) -> String? {
        Section(rawValue: section) == .suggestions && !suggestions.isEmpty
            ? (kind == .webVideo ? "Recent Web Videos" : "History")
            : nil
    }

    override func tableView(
        _ tableView: UITableView,
        titleForFooterInSection section: Int
    ) -> String? {
        guard Section(rawValue: section) == .fields else { return nil }
        return fieldsFooter()
    }

    private func fieldsFooter() -> String {
        Self.fieldsFooter(
            kind: kind,
            rawURL: urlField.text ?? "",
            hasTargetShow: targetShowId != nil
        )
    }

    /// Words under the two fields: what a recognised video link will do, else what
    /// the sheet is for. The video sheet also says when a link is not a video.
    static func fieldsFooter(kind: Kind, rawURL: String, hasTargetShow: Bool) -> String {
        if let link = videoLink(from: rawURL) {
            return "Plays fullscreen as a \(link.providerName) video."
        }
        switch kind {
        case .website:
            return hasTargetShow
                ? "Adds a website card to this Show. Matching History fills in as you type."
                : "Saved sites show up here as you type."
        case .webVideo:
            let typed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
            if typed.contains("."),
               (try? WebPageStore.normalizedHTTPSURL(from: typed)) != nil {
                return "This isn't a YouTube, Vimeo or video file link."
            }
            return hasTargetShow
                ? "Adds a video card to this Show from a YouTube or Vimeo link, "
                    + "or a link to a video file."
                : "Paste a YouTube or Vimeo link, or a link to a video file."
        }
    }

    override func tableView(
        _ tableView: UITableView,
        cellForRowAt indexPath: IndexPath
    ) -> UITableViewCell {
        switch Section(rawValue: indexPath.section) {
        case .fields:
            let cell = tableView.dequeueReusableCell(
                withIdentifier: "field", for: indexPath
            )
            cell.selectionStyle = .none
            let field = FieldRow(rawValue: indexPath.row) == .url ? urlField : titleField
            install(field, in: cell)
            return cell
        case .paste:
            let cell = tableView.dequeueReusableCell(
                withIdentifier: "paste", for: indexPath
            )
            var config = cell.defaultContentConfiguration()
            config.text = "Paste Link"
            config.textProperties.color = .tintColor
            config.image = UIImage(systemName: "doc.on.clipboard")
            cell.contentConfiguration = config
            cell.accessibilityTraits = .button
            return cell
        case .suggestions:
            let cell = tableView.dequeueReusableCell(
                withIdentifier: "suggestion", for: indexPath
            )
            let page = suggestions[indexPath.row]
            var config = cell.defaultContentConfiguration()
            config.text = page.title
            config.secondaryText = page.url.host ?? page.url.absoluteString
            config.image = UIImage(
                systemName: page.videoLink != nil
                    ? ThumbnailTypeIcon.webVideo.systemName
                    : "clock.arrow.circlepath"
            )
            cell.contentConfiguration = config
            cell.accessoryType = .disclosureIndicator
            cell.selectionStyle = .default
            return cell
        case .none:
            return UITableViewCell()
        }
    }

    override func tableView(
        _ tableView: UITableView,
        didSelectRowAt indexPath: IndexPath
    ) {
        tableView.deselectRow(at: indexPath, animated: true)
        if Section(rawValue: indexPath.section) == .paste {
            pasteLink()
            return
        }
        guard Section(rawValue: indexPath.section) == .suggestions,
              suggestions.indices.contains(indexPath.row) else { return }
        selectSuggestion(suggestions[indexPath.row])
    }

    // MARK: - UITextFieldDelegate

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        switch Self.keyboardReturnAction(isURLField: textField === urlField) {
        case .focusTitle:
            titleField.becomeFirstResponder()
        case .hideKeyboard:
            textField.resignFirstResponder()
        }
        return true
    }

    /// Keyboard check/Done never saves — the nav-bar Add button does.
    static func keyboardReturnAction(isURLField: Bool) -> KeyboardReturnAction {
        isURLField ? .focusTitle : .hideKeyboard
    }

    enum KeyboardReturnAction {
        case focusTitle
        case hideKeyboard
    }

    // MARK: - Private

    /// Dismisses compose, then reports the new page so the Show grid can scroll to it.
    private func finishAdding(_ page: WebPage) {
        let notify = onAdded
        dismiss(animated: true) {
            notify?(page.id)
        }
    }

    private func configure(_ field: UITextField, placeholder: String, url: Bool) {
        field.placeholder = placeholder
        field.clearButtonMode = .whileEditing
        field.autocapitalizationType = url ? .none : .words
        field.autocorrectionType = url ? .no : .default
        field.keyboardType = url ? .URL : .default
        field.textContentType = url ? .URL : .none
        field.returnKeyType = url ? .next : .done
        field.delegate = self
        field.addTarget(
            self,
            action: #selector(fieldEditingChanged),
            for: .editingChanged
        )
        if !url {
            UserDisplayName.configureTextField(field)
        }
    }

    private func install(_ field: UITextField, in cell: UITableViewCell) {
        field.removeFromSuperview()
        field.translatesAutoresizingMaskIntoConstraints = false
        cell.contentView.addSubview(field)
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(
                equalTo: cell.contentView.layoutMarginsGuide.leadingAnchor
            ),
            field.trailingAnchor.constraint(
                equalTo: cell.contentView.layoutMarginsGuide.trailingAnchor
            ),
            field.topAnchor.constraint(
                equalTo: cell.contentView.topAnchor, constant: 12
            ),
            field.bottomAnchor.constraint(
                equalTo: cell.contentView.bottomAnchor, constant: -12
            )
        ])
    }

    private func refreshSuggestions() {
        let query = urlField.text ?? ""
        let titleQuery = titleField.text ?? ""
        let needle = query.isEmpty ? titleQuery : query
        let next: [WebPage]
        if kind == .webVideo {
            // Filter before cutting to eight, or a History full of sites hides them.
            next = Array(
                WebPageStore.shared.suggestions(matching: needle, limit: 500)
                    .filter { $0.videoLink != nil }
                    .prefix(8)
            )
        } else {
            next = WebPageStore.shared.suggestions(matching: needle)
        }
        guard next != suggestions else { return }
        suggestions = next
        tableView.reloadSections(IndexSet(integer: Section.suggestions.rawValue), with: .fade)
    }

    private func updateAddEnabled() {
        let raw = urlField.text ?? ""
        addButton.isEnabled = !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
