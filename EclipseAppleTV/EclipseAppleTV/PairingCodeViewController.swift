//
//  PairingCodeViewController.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// Full-screen pairing code, readable from across a room.
///
/// Replaces a system alert whose code was small grey text. Done starts focused, so
/// pressing Select to close never changes the code someone is typing; New Code asks
/// for a fresh one. Menu closes it. The code follows `pairingPINDidChange`, so it
/// stays right after a wrong-code lock-out or a pair from another phone.
final class PairingCodeViewController: UIViewController {

    // MARK: - Properties

    private let currentPIN: () -> String
    private let rotatePIN: () -> String

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.text = PairingCopy.title
        label.font = UIFont.systemFont(ofSize: 64, weight: .bold)
        label.textColor = .white
        label.textAlignment = .center
        label.accessibilityTraits = .header
        return label
    }()

    private let stepsLabel: UILabel = {
        let label = UILabel()
        label.text = PairingCopy.steps
        label.font = UIFont.systemFont(ofSize: 38, weight: .regular)
        label.textColor = UIColor(white: 0.8, alpha: 1)
        label.textAlignment = .center
        label.numberOfLines = 0
        return label
    }()

    private let codeLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.monospacedDigitSystemFont(ofSize: 180, weight: .bold)
        label.textColor = .white
        label.textAlignment = .center
        label.accessibilityIdentifier = "pairingCodeLarge"
        return label
    }()

    private lazy var doneButton = makeButton(title: "Done", action: #selector(doneTapped))
    private lazy var newCodeButton = makeButton(title: "New Code", action: #selector(newCodeTapped))

    // MARK: - Initialization

    /// - Parameters:
    ///   - currentPIN: Reads the code to show now.
    ///   - rotatePIN: Makes and returns a fresh code.
    init(currentPIN: @escaping () -> String, rotatePIN: @escaping () -> String) {
        self.currentPIN = currentPIN
        self.rotatePIN = rotatePIN
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.92)

        let buttons = UIStackView(arrangedSubviews: [doneButton, newCodeButton])
        buttons.axis = .horizontal
        buttons.spacing = 60

        let stack = UIStackView(arrangedSubviews: [titleLabel, stepsLabel, codeLabel, buttons])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 40
        stack.setCustomSpacing(20, after: stepsLabel)
        stack.setCustomSpacing(60, after: codeLabel)
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualToConstant: 1300),
            doneButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 300),
            newCodeButton.widthAnchor.constraint(equalTo: doneButton.widthAnchor)
        ])

        refreshCode()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(pinChanged),
            name: .pairingPINDidChange,
            object: nil
        )
    }

    override var preferredFocusEnvironments: [UIFocusEnvironment] {
        [doneButton]
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if presses.contains(where: { $0.type == .menu }) {
            dismiss(animated: true)
            return
        }
        super.pressesBegan(presses, with: event)
    }

    // MARK: - Private Methods

    private func makeButton(title: String, action: Selector) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal)
        // tvOS paints a focused system button white; keep its words readable.
        button.setTitleColor(.black, for: .focused)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 38, weight: .medium)
        button.addTarget(self, action: action, for: .primaryActionTriggered)
        return button
    }

    private func refreshCode() {
        let pin = currentPIN()
        codeLabel.text = PairingCopy.formatted(pin)
        codeLabel.accessibilityLabel = "Pairing Code \(PeerPairing.normalizePIN(pin))"
    }

    @objc private func pinChanged() {
        DispatchQueue.main.async { [weak self] in self?.refreshCode() }
    }

    @objc private func doneTapped() {
        dismiss(animated: true)
    }

    @objc private func newCodeTapped() {
        _ = rotatePIN()
        refreshCode()
    }
}
