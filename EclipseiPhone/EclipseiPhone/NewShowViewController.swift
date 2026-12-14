//
//  NewShowViewController.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// New Show sheet: a name, then the display the Show is made for.
///
/// Display starts on Standard (16:9) whatever Display Mode the app is in. The
/// other choices are Vertical, this phone's saved custom sizes, and a size typed
/// here. Nothing changes until Create: a size typed here is kept on the sheet
/// and saved with the Show, so the output of the Show that is open now never
/// moves while the sheet is up.
final class NewShowViewController: UITableViewController, UITextFieldDelegate {

    private enum Section: Int, CaseIterable {
        case name
        case display
    }

    /// Invoked with the trimmed name and the chosen display when Create is tapped.
    private let onCreate: (String, NewShowDisplayChoice) -> Void

    private let nameField = UITextField()
    /// "Already taken" under the name. Always in place (empty when the name is
    /// free), because reloading the section to show it would drop the keyboard.
    private let takenLabel = UILabel()
    private var choice: NewShowDisplayChoice = .standard
    /// A custom size typed into this sheet (not one of the saved sizes).
    private var pendingSize: ShowScreenSize?
    private lazy var createButton = UIBarButtonItem(
        title: "Create", style: .done, target: self, action: #selector(createTapped)
    )

    /// - Parameter onCreate: Called once, after the sheet has closed.
    init(onCreate: @escaping (String, NewShowDisplayChoice) -> Void) {
        self.onCreate = onCreate
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The sheet inside its navigation bar, ready to present.
    static func makeSheet(
        onCreate: @escaping (String, NewShowDisplayChoice) -> Void
    ) -> UINavigationController {
        let nav = UINavigationController(rootViewController: NewShowViewController(onCreate: onCreate))
        nav.modalPresentationStyle = .formSheet
        return nav
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "New Show"
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        tableView.keyboardDismissMode = .interactive
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .cancel, target: self, action: #selector(cancelTapped)
        )
        navigationItem.rightBarButtonItem = createButton

        nameField.placeholder = "Show name"
        nameField.autocapitalizationType = .words
        nameField.clearButtonMode = .whileEditing
        nameField.returnKeyType = .done
        nameField.enablesReturnKeyAutomatically = true
        nameField.delegate = self
        nameField.accessibilityLabel = "Show name"
        UserDisplayName.configureTextField(nameField)
        nameField.addTarget(self, action: #selector(nameChanged), for: .editingChanged)
        refreshCreateButton()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        nameField.becomeFirstResponder()
    }

    // MARK: - Name

    private var isNameTaken: Bool {
        let trimmed = (nameField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && LocalAlbumStore.shared.isNameTaken(trimmed)
    }

    private var validName: String? {
        guard !isNameTaken else { return nil }
        return UserDisplayName.normalized(nameField.text ?? "")
    }

    @objc private func nameChanged() {
        refreshCreateButton()
        takenLabel.text = isNameTaken ? "Already taken" : nil
    }

    private func refreshCreateButton() {
        createButton.isEnabled = validName != nil
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        guard validName != nil else { return false }
        createTapped()
        return true
    }

    // MARK: - Actions

    @objc private func cancelTapped() {
        dismiss(animated: true)
    }

    @objc private func createTapped() {
        guard let name = validName else { return }
        let choice = choice
        let onCreate = onCreate
        view.endEditing(true)
        dismiss(animated: true) {
            onCreate(name, choice)
        }
    }

    // MARK: - Display rows

    /// Standard, Vertical, one per saved or typed custom size; then the Add row.
    private var choices: [NewShowDisplayChoice] {
        NewShowDisplayChoice.choices(
            saved: ExternalOutputSettings.customSizes, pending: pendingSize
        )
    }

    /// Saved name for a custom shape ("Lobby wall"), else "Custom".
    private func customTitle(for size: ShowScreenSize) -> String {
        let saved = ExternalOutputSettings.customSizes.first {
            $0.width == size.width && $0.height == size.height
        }
        guard let name = saved?.name, name != size.sizeLabel else { return "Custom" }
        return name
    }

    // MARK: - Table

    override func numberOfSections(in tableView: UITableView) -> Int {
        Section.allCases.count
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        Section(rawValue: section) == .name ? 1 : choices.count + 1
    }

    override func tableView(
        _ tableView: UITableView,
        titleForHeaderInSection section: Int
    ) -> String? {
        Section(rawValue: section) == .display ? "Display" : nil
    }

    override func tableView(
        _ tableView: UITableView,
        titleForFooterInSection section: Int
    ) -> String? {
        switch Section(rawValue: section) {
        case .name:
            return nil
        case .display:
            return """
            The screen this Show is made for. Standard fits a normal TV. Use a custom \
            size for a screen that is not 16:9, such as an LED wall. You can change \
            it later in Settings → Display Mode.
            """
        case .none:
            return nil
        }
    }

    override func tableView(
        _ tableView: UITableView,
        cellForRowAt indexPath: IndexPath
    ) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        cell.accessoryType = .none
        cell.selectionStyle = .default
        nameFieldIfHosted(in: cell)?.removeFromSuperview()
        var config = cell.defaultContentConfiguration()

        guard Section(rawValue: indexPath.section) == .display else {
            cell.contentConfiguration = nil
            cell.selectionStyle = .none
            hostNameField(in: cell)
            return cell
        }

        let rows = choices
        if rows.indices.contains(indexPath.row) {
            let row = rows[indexPath.row]
            switch row {
            case .standard:
                config.text = "Standard (16:9)"
            case .vertical:
                config.text = "Vertical (9:16)"
            case .custom(let size):
                config.text = customTitle(for: size)
                config.secondaryText = size.sizeLabel
            }
            cell.accessoryType = row == choice ? .checkmark : .none
        } else {
            config.text = "Custom Size…"
            config.textProperties.color = view.tintColor
        }
        cell.contentConfiguration = config
        return cell
    }

    override func tableView(
        _ tableView: UITableView,
        viewForFooterInSection section: Int
    ) -> UIView? {
        guard Section(rawValue: section) == .name else { return nil }
        let footer = UIView()
        takenLabel.font = .preferredFont(forTextStyle: .footnote)
        takenLabel.adjustsFontForContentSizeCategory = true
        takenLabel.textColor = .secondaryLabel
        takenLabel.translatesAutoresizingMaskIntoConstraints = false
        footer.addSubview(takenLabel)
        let guide = footer.layoutMarginsGuide
        NSLayoutConstraint.activate([
            takenLabel.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 12),
            takenLabel.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            takenLabel.topAnchor.constraint(equalTo: footer.topAnchor, constant: 6)
        ])
        return footer
    }

    override func tableView(
        _ tableView: UITableView,
        heightForFooterInSection section: Int
    ) -> CGFloat {
        Section(rawValue: section) == .name ? 28 : UITableView.automaticDimension
    }

    private func nameFieldIfHosted(in cell: UITableViewCell) -> UITextField? {
        nameField.superview === cell.contentView ? nameField : nil
    }

    private func hostNameField(in cell: UITableViewCell) {
        nameField.translatesAutoresizingMaskIntoConstraints = false
        cell.contentView.addSubview(nameField)
        let guide = cell.contentView.layoutMarginsGuide
        NSLayoutConstraint.activate([
            nameField.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            nameField.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            nameField.topAnchor.constraint(equalTo: cell.contentView.topAnchor),
            nameField.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor),
            nameField.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard Section(rawValue: indexPath.section) == .display else { return }
        let rows = choices
        guard rows.indices.contains(indexPath.row) else {
            presentCustomSizePrompt()
            return
        }
        choice = rows[indexPath.row]
        reloadDisplayRows()
    }

    /// Redraws the Display rows in place, so the name keeps the keyboard.
    private func reloadDisplayRows() {
        UIView.performWithoutAnimation {
            tableView.reloadSections(IndexSet(integer: Section.display.rawValue), with: .none)
        }
    }

    // MARK: - Custom size

    /// Width / height alert. The size is chosen for this Show and listed on the
    /// sheet; it joins this phone's saved sizes when the Show is created.
    private func presentCustomSizePrompt() {
        let alert = UIAlertController(
            title: "Custom Size",
            message: "Enter the screen’s width and height. Only the proportions matter.",
            preferredStyle: .alert
        )
        alert.addTextField { field in
            field.placeholder = "Width"
            field.keyboardType = .numberPad
        }
        alert.addTextField { field in
            field.placeholder = "Height"
            field.keyboardType = .numberPad
        }
        let use = UIAlertAction(title: "Use", style: .default) { [weak self, weak alert] _ in
            guard let self, let fields = alert?.textFields, fields.count == 2,
                  let (width, height) = SettingsDisplayModeViewController.parsedSize(
                      fields[0].text, fields[1].text
                  ),
                  let size = ShowScreenSize(width: width, height: height)
            else { return }
            let isSaved = ExternalOutputSettings.customSizes.contains {
                $0.width == width && $0.height == height
            }
            if !isSaved { self.pendingSize = size }
            self.choice = .custom(size)
            self.reloadDisplayRows()
        }
        use.isEnabled = false
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(use)
        alert.preferredAction = use
        for field in alert.textFields ?? [] {
            field.addAction(UIAction { [weak alert] _ in
                guard let fields = alert?.textFields, fields.count == 2 else { return }
                use.isEnabled = SettingsDisplayModeViewController.parsedSize(
                    fields[0].text, fields[1].text
                ) != nil
            }, for: .editingChanged)
        }
        present(alert, animated: true)
    }
}
