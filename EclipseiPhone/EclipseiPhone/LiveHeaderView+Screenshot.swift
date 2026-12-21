//
//  LiveHeaderView+Screenshot.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Screenshot

/// The live preview as the audience sees it, for the header's Screenshot button.
extension LiveHeaderView {

    /// Views that are part of the audience picture. Everything else in the hero
    /// (badges, buttons, transport, hints) is the operator's and is left out.
    private var audiencePictureViews: [UIView] {
        var views: [UIView?] = [
            imageView, countdownClockLabel, prompterLinesView,
            liveOverlayHost, webPreviewHost, pdfPreviewHost, screensaverPreview,
            countdownBackground, libraryVideoHost, cameraPreviewHost
        ]
        views.append(viewWithTag(Self.ptzPreviewTag))
        return views.compactMap { $0 }
    }

    /// Draws the hero's picture without its controls, about
    /// `LiveScreenshot.targetLongSide` pixels on the long side.
    ///
    /// The operator's views are hidden only for the length of this call, inside
    /// one turn of the main queue, so nothing is seen to blink.
    /// - Returns: The picture, or nil while the hero has no size.
    func audienceStill() -> UIImage? {
        guard bounds.width > 1, bounds.height > 1 else { return nil }
        let keep = Set(audiencePictureViews.map(ObjectIdentifier.init))
        let chrome = subviews.filter { !keep.contains(ObjectIdentifier($0)) && !$0.isHidden }
        let radius = layer.cornerRadius
        let gradientWasHidden = gradientLayer.isHidden

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        chrome.forEach { $0.isHidden = true }
        gradientLayer.isHidden = true
        // Square corners: the screen has none.
        layer.cornerRadius = 0
        let format = UIGraphicsImageRendererFormat()
        format.scale = LiveScreenshot.targetLongSide / max(bounds.width, bounds.height)
        format.opaque = true
        let image = UIGraphicsImageRenderer(bounds: bounds, format: format).image { context in
            UIColor.black.setFill()
            context.fill(bounds)
            drawHierarchy(in: bounds, afterScreenUpdates: true)
        }
        layer.cornerRadius = radius
        gradientLayer.isHidden = gradientWasHidden
        chrome.forEach { $0.isHidden = false }
        CATransaction.commit()
        return image
    }

    /// A quick blink over the picture: the shutter, as on the Mac.
    func playScreenshotBlink() {
        let flash = UIView(frame: bounds)
        flash.backgroundColor = .white
        flash.alpha = 0.85
        flash.isUserInteractionEnabled = false
        flash.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(flash)
        UIView.animate(
            withDuration: 0.22,
            delay: 0.02,
            options: [.curveEaseOut],
            animations: { flash.alpha = 0 },
            completion: { _ in flash.removeFromSuperview() }
        )
    }
}
