//
//  PairingHintView.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// "Link your iPhone … 289 975" along the bottom of the library grid.
///
/// Used as the grid's `backgroundView`, so it hides and shows with the grid and
/// never takes focus. Shown until the first iPhone pairs (`PairingCopy.showsGridHint`):
/// a new TV, or an App Reviewer, otherwise sees sample pictures with no clue that
/// the app is driven from a phone.
final class PairingHintView: UIView {

    // MARK: - Properties

    private let pill: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.white.withAlphaComponent(0.1)
        view.layer.cornerRadius = 24
        view.layer.cornerCurve = .continuous
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()

    private let label: UILabel = {
        let label = UILabel()
        label.textAlignment = .center
        label.numberOfLines = 1
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.7
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    // MARK: - Initialization

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        addSubview(pill)
        pill.addSubview(label)

        NSLayoutConstraint.activate([
            pill.centerXAnchor.constraint(equalTo: centerXAnchor),
            // Fixed 70 pt: a background view gets no safe-area inset, and TVs crop the edges.
            pill.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -70),
            pill.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -240),
            label.topAnchor.constraint(equalTo: pill.topAnchor, constant: 22),
            label.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -22),
            label.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 40),
            label.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -40)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Public Interface

    /// Shows or hides the hint and puts the current code in it.
    /// - Parameters:
    ///   - pin: The six-digit pairing code.
    ///   - hasPairedPhone: At least one iPhone has paired with this TV.
    func update(pin: String, hasPairedPhone: Bool) {
        pill.isHidden = !PairingCopy.showsGridHint(hasPairedPhone: hasPairedPhone)
        let text = NSMutableAttributedString(
            string: PairingCopy.gridHintLead + "  ",
            attributes: [
                .font: UIFont.systemFont(ofSize: 32, weight: .regular),
                .foregroundColor: UIColor(white: 0.85, alpha: 1)
            ]
        )
        text.append(NSAttributedString(
            string: PairingCopy.formatted(pin),
            attributes: [
                .font: UIFont.monospacedDigitSystemFont(ofSize: 40, weight: .bold),
                .foregroundColor: UIColor.white
            ]
        ))
        label.attributedText = text
        label.accessibilityLabel = "\(PairingCopy.gridHintLead) \(PeerPairing.normalizePIN(pin))"
    }
}
