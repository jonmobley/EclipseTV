//
//  ShowCardShape.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// Shape and column rules for the cards in an open Show's grid.
///
/// Cards take the shape of the output picture, like the live preview above
/// them (and like the Mac's Show cards): a custom screen size or an odd-shaped
/// screen gives wide, short cards instead of 16:9 ones. Very wide screens
/// (an LED wall) drop columns so each card stays readable.
enum ShowCardShape {
    /// Cards at least this many times wider than tall count as very wide.
    static let veryWideAspect: CGFloat = 2.5

    /// Widest grid that counts as a phone held upright (Pro Max is 440pt).
    static let phoneUprightMaxWidth: CGFloat = 500

    /// Width ÷ height of a Show card right now.
    static var current: CGFloat {
        cardAspect(
            orientation: ExternalOutputSettings.orientation,
            outputAspect: ExternalOutputSettings.outputAspectRatio
        )
    }

    /// Width ÷ height of a Show card.
    /// - Parameters:
    ///   - orientation: The Display Mode.
    ///   - outputAspect: Width ÷ height of the output picture.
    /// - Returns: The output's shape in Landscape, else the Display Mode's.
    static func cardAspect(
        orientation: ExternalOutputOrientation,
        outputAspect: CGFloat
    ) -> CGFloat {
        guard orientation == .landscape, outputAspect > 0 else {
            return orientation.aspectRatio
        }
        return outputAspect
    }

    /// Display Mode whose column counts suit cards of this shape: a custom
    /// size taller than wide packs like Vertical, anything else like Landscape.
    static func columnOrientation(forCardAspect aspect: CGFloat) -> ExternalOutputOrientation {
        aspect < 1 ? .portrait : .landscape
    }

    /// Columns for cards of `cardAspect`, starting from the usual count.
    /// - Parameters:
    ///   - base: Columns the Display Mode would use at this width.
    ///   - cardAspect: Width ÷ height of the cards.
    ///   - containerWidth: Width of the grid.
    /// - Returns: One column on a phone held upright for very wide cards, one
    ///   fewer elsewhere; `base` for every other shape.
    static func columns(
        _ base: Int,
        cardAspect: CGFloat,
        containerWidth: CGFloat
    ) -> Int {
        guard cardAspect >= veryWideAspect else { return max(base, 1) }
        if containerWidth > 0, containerWidth < phoneUprightMaxWidth { return 1 }
        return max(base - 1, 1)
    }
}
