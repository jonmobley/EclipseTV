//
//  MediaImportProgressView.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// Small bar shown while picked media is being added. It covers only itself, so
/// the rest of the app stays usable.
///
/// A determinate bar when the system tells us how far along the download is, a
/// spinner when it hasn't said yet, and a Cancel that stops it.
final class MediaImportProgressView: UIView {

    /// Called when the user taps Cancel.
    var onCancel: (() -> Void)?

    private let titleLabel = UILabel()
    private let progressBar = UIProgressView(progressViewStyle: .default)
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let cancelButton = UIButton(type: .system)
    private var isShown = false

    // MARK: - Init

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupUI()
    }

    // MARK: - Updates

    /// Sets the message and progress.
    ///
    /// - Parameters:
    ///   - title: What the import is doing right now.
    ///   - fraction: Combined download progress, or nil while unknown.
    ///   - canCancel: False once a cancel is already unwinding.
    func update(title: String, fraction: Double?, canCancel: Bool = true) {
        titleLabel.text = title
        if let fraction {
            spinner.stopAnimating()
            spinner.isHidden = true
            progressBar.isHidden = false
            progressBar.setProgress(Float(min(max(fraction, 0), 1)), animated: true)
        } else {
            progressBar.isHidden = true
            spinner.isHidden = false
            spinner.startAnimating()
        }
        cancelButton.isEnabled = canCancel
        cancelButton.alpha = canCancel ? 1 : 0.4
    }

    /// Fades the bar in or out. Repeat calls with the same value do nothing,
    /// so per-tick renders don't restart the animation.
    func setVisible(_ visible: Bool) {
        guard visible != isShown else { return }
        isShown = visible
        if visible { isHidden = false }
        UIView.animate(withDuration: 0.2) {
            self.alpha = visible ? 1 : 0
        } completion: { _ in
            if !visible {
                self.isHidden = true
                self.spinner.stopAnimating()
                self.progressBar.setProgress(0, animated: false)
            }
        }
    }

    // MARK: - Setup

    private func setupUI() {
        backgroundColor = UIColor.black.withAlphaComponent(0.88)
        layer.applyContinuousCorner(radius: CornerRadii.card)
        layer.borderWidth = 1
        layer.borderColor = UIColor.white.withAlphaComponent(0.15).cgColor
        alpha = 0
        isHidden = true

        titleLabel.textAlignment = .natural
        titleLabel.textColor = .white
        titleLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        titleLabel.numberOfLines = 2

        progressBar.progressTintColor = .systemBlue
        progressBar.trackTintColor = UIColor.white.withAlphaComponent(0.25)
        progressBar.isHidden = true

        spinner.color = .white
        spinner.hidesWhenStopped = false
        spinner.isHidden = true
        spinner.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)

        cancelButton.setTitle("Cancel", for: .normal)
        cancelButton.titleLabel?.font = .systemFont(ofSize: 17, weight: .medium)
        cancelButton.setTitleColor(.systemRed, for: .normal)
        cancelButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
        cancelButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        cancelButton.setContentHuggingPriority(.required, for: .horizontal)

        [titleLabel, progressBar, spinner, cancelButton].forEach {
            addSubview($0)
            $0.translatesAutoresizingMaskIntoConstraints = false
        }

        activateConstraints()
    }

    private func activateConstraints() {
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            titleLabel.trailingAnchor.constraint(
                equalTo: cancelButton.leadingAnchor, constant: -12
            ),

            progressBar.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 10),
            progressBar.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            progressBar.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            progressBar.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14),

            spinner.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            spinner.centerYAnchor.constraint(equalTo: progressBar.centerYAnchor),
            spinner.heightAnchor.constraint(equalToConstant: 14),

            cancelButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            cancelButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            cancelButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 60),
            cancelButton.heightAnchor.constraint(equalToConstant: 44)
        ])
    }

    @objc private func cancelTapped() {
        onCancel?()
    }
}
