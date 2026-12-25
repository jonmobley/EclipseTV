//
//  SyncSpinnerView.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// Small turning arrows in the header while iCloud content is arriving.
/// Stands still with Reduce Motion on.
final class SyncSpinnerView: UIImageView {

    private static let spinKey = "spin"

    init() {
        super.init(image: UIImage(
            systemName: "arrow.triangle.2.circlepath",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        ))
        tintColor = .secondaryLabel
        contentMode = .center
        isHidden = true
        isAccessibilityElement = true
        accessibilityLabel = "Syncing from iCloud"
        accessibilityIdentifier = "home.sync.spinner"
        translatesAutoresizingMaskIntoConstraints = false
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(updateSpin),
            name: UIAccessibility.reduceMotionStatusDidChangeNotification,
            object: nil
        )
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHidden: Bool {
        didSet { updateSpin() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateSpin()
    }

    @objc private func updateSpin() {
        guard !isHidden, window != nil, !UIAccessibility.isReduceMotionEnabled else {
            layer.removeAnimation(forKey: Self.spinKey)
            return
        }
        guard layer.animation(forKey: Self.spinKey) == nil else { return }
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0
        spin.toValue = 2 * Double.pi
        spin.duration = 1.2
        spin.repeatCount = .infinity
        // Otherwise leaving the app strips it and the arrows come back stopped.
        spin.isRemovedOnCompletion = false
        layer.add(spin, forKey: Self.spinKey)
    }
}
