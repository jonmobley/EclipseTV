//
//  TitleSlideBlend.swift
//  EclipseiPhone
//
//  The colour blends a slide's background can use (the same eight as the
//  Mac), your own two colours, and the slide design helpers that need them.
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import SwiftUI
import UIKit

// MARK: - TitleSlideBlend

/// Two colours blended corner to corner, with a soft glow.
struct TitleSlideBlend: Identifiable, Equatable {

    // MARK: - Properties

    let id: String
    let name: String
    let startHex: UInt32
    let endHex: UInt32
    let glowHex: UInt32

    var start: Color { Self.color(startHex) }
    var end: Color { Self.color(endHex) }
    var glow: Color { Self.color(glowHex) }

    // MARK: - Catalog

    /// The built-in blends, in the Mac's order and colours.
    static let all: [TitleSlideBlend] = [
        TitleSlideBlend(id: "indigo", name: "Indigo", startHex: 0x141A52, endHex: 0x5B1A8F, glowHex: 0x1F5FD0),
        TitleSlideBlend(id: "lagoon", name: "Lagoon", startHex: 0x062C33, endHex: 0x0D5F7A, glowHex: 0x17A58C),
        TitleSlideBlend(id: "amber", name: "Amber", startHex: 0x4A1A05, endHex: 0xA8730A, glowHex: 0xD99A2B),
        TitleSlideBlend(id: "berry", name: "Berry", startHex: 0x2C0840, endHex: 0x9C1F55, glowHex: 0xD94F8F),
        TitleSlideBlend(id: "forest", name: "Forest", startHex: 0x06281A, endHex: 0x1F6B3A, glowHex: 0x5FBF4A),
        TitleSlideBlend(id: "ember", name: "Ember", startHex: 0x3D0A0A, endHex: 0xA5321A, glowHex: 0xE8703A),
        TitleSlideBlend(id: "ocean", name: "Ocean", startHex: 0x051B3F, endHex: 0x0E4C92, glowHex: 0x2FA3E0),
        TitleSlideBlend(id: "slate", name: "Slate", startHex: 0x14171C, endHex: 0x3A4250, glowHex: 0x7C8799)
    ]

    // MARK: - Own Colours

    static let ownID = "own"

    /// A blend of any two colours; the glow is a lighter second colour.
    static func own(startHex: UInt32, endHex: UInt32) -> TitleSlideBlend {
        TitleSlideBlend(id: ownID, name: "Your Colours", startHex: startHex, endHex: endHex, glowHex: lightened(endHex))
    }

    var isOwn: Bool { id == Self.ownID }

    // MARK: - Colours

    /// A colour from 0xRRGGBB.
    static func color(_ hex: UInt32) -> Color {
        Color(
            red: Double((hex >> 16) & 0xFF) / channelMax,
            green: Double((hex >> 8) & 0xFF) / channelMax,
            blue: Double(hex & 0xFF) / channelMax
        )
    }

    /// A colour as 0xRRGGBB, or nil when it has no red, green and blue.
    static func hex(of color: Color) -> UInt32? {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
        let parts = [red, green, blue].map { UInt32((min(max(Double($0), 0), 1) * channelMax).rounded()) }
        return parts[0] << 16 | parts[1] << 8 | parts[2]
    }

    // MARK: - Private Helpers

    private static let channelMax = 255.0
    private static let glowLift = 0.35

    private static func lightened(_ hex: UInt32) -> UInt32 {
        let lift: (UInt32) -> UInt32 = { part in
            let value = Double(part & 0xFF)
            return UInt32((value + (channelMax - value) * glowLift).rounded())
        }
        return lift(hex >> 16) << 16 | lift(hex >> 8) << 8 | lift(hex)
    }
}

// MARK: - SlideDesign Blends and Pictures

extension SlideDesign {

    /// Largest side of a picture kept inside a design, in pixels.
    static let storedPictureSide: CGFloat = 2400

    /// A slide with a blend for its background and nothing on it.
    init(blend: TitleSlideBlend, isVertical: Bool = false) {
        self.init(startHex: blend.startHex, endHex: blend.endHex, glowHex: blend.glowHex, isVertical: isVertical)
    }

    /// The blend made of this design's colours.
    var blend: TitleSlideBlend {
        get {
            TitleSlideBlend.all.first { $0.startHex == startHex && $0.endHex == endHex }
                ?? .own(startHex: startHex, endHex: endHex)
        }
        set {
            startHex = newValue.startHex
            endHex = newValue.endHex
            glowHex = newValue.glowHex
        }
    }

    /// A picture as PNG bytes small enough to keep inside a design.
    /// - Parameter image: Any picture.
    static func storedData(for image: UIImage) -> Data? {
        let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let longest = max(pixels.width, pixels.height)
        guard longest > 0 else { return nil }
        let ratio = min(1, storedPictureSide / longest)
        let target = CGSize(width: (pixels.width * ratio).rounded(), height: (pixels.height * ratio).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: target, format: format).pngData { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
