//
//  ExternalDisplayManager+Screenshot.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Screenshot

extension ExternalDisplayManager {

    /// The AirPlay / HDMI screen's own picture, covers included (a Freeze still,
    /// a white Blackout), at the screen's pixel size.
    /// - Returns: The picture, or nil when no screen is attached.
    func audienceStill() -> UIImage? {
        guard isConnected, let window = externalWindow,
              window.bounds.width > 1, window.bounds.height > 1 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = window.screen.scale
        format.opaque = true
        return UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { context in
            UIColor.black.setFill()
            context.fill(window.bounds)
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
        }
    }
}
