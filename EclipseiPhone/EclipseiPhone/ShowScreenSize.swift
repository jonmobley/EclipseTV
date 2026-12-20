//
//  ShowScreenSize.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation

/// The custom screen shape a Show is made for (e.g. a 2048×768 LED wall).
///
/// Stored on the Show itself as plain width and height, not as a pointer to one
/// of this phone's saved sizes (`ExternalOutputCustomSize`): those are saved per
/// device, and a Show opened on another device must get the same shape. A Show
/// with no `ShowScreenSize` uses the standard full-screen picture.
struct ShowScreenSize: Codable, Equatable, Hashable {

    /// Surface width (≥ `ExternalOutputCustomSize.minimumEdge`).
    var width: Int

    /// Surface height (≥ `ExternalOutputCustomSize.minimumEdge`).
    var height: Int

    /// Nil when either edge is too small to describe a screen.
    init?(width: Int, height: Int) {
        guard ExternalOutputCustomSize.isValid(width: width, height: height) else { return nil }
        self.width = width
        self.height = height
    }

    /// The shape of one of this phone's saved custom sizes.
    init(_ size: ExternalOutputCustomSize) {
        width = size.width
        height = size.height
    }

    /// Compact size, e.g. `2048×768`.
    var sizeLabel: String { "\(width)×\(height)" }
}

/// What the New Show sheet offers under Display.
enum NewShowDisplayChoice: Equatable {
    /// Landscape, full screen (16:9). The default.
    case standard
    /// Vertical (9:16), for a portrait-mounted TV.
    case vertical
    /// Landscape, fitted to a custom screen shape.
    case custom(ShowScreenSize)

    /// Display Mode the new Show belongs to. Custom sizes are Landscape only.
    var orientation: ExternalOutputOrientation {
        self == .vertical ? .portrait : .landscape
    }

    /// The new Show's own screen size, or nil for the standard picture.
    var screenSize: ShowScreenSize? {
        if case .custom(let size) = self { return size }
        return nil
    }

    /// Choices in sheet order: Standard, Vertical, then one per distinct shape
    /// among the saved custom sizes, then `pending` (a size typed into the sheet)
    /// when it is not already listed.
    static func choices(
        saved: [ExternalOutputCustomSize],
        pending: ShowScreenSize?
    ) -> [NewShowDisplayChoice] {
        let candidates = saved.map { ShowScreenSize($0) } + (pending.map { [$0] } ?? [])
        var shapes: [ShowScreenSize] = []
        for shape in candidates where !shapes.contains(shape) {
            shapes.append(shape)
        }
        return [.standard, .vertical] + shapes.map { .custom($0) }
    }
}

// MARK: - Applying a Show's size

extension ExternalOutputSettings {

    /// Which of two screen sizes the output should take right now, if it must change.
    ///
    /// - Parameters:
    ///   - showSize: The Show's own size (nil = standard).
    ///   - showOrientation: The Show's Display Mode.
    ///   - active: The custom size shaping the output now.
    /// - Returns: `.some(size)` when the output must switch to `size` (nil inside
    ///   means full screen); `.none` when nothing should change. A Vertical Show
    ///   never changes it: custom sizes are inactive there and the selection is kept.
    static func screenSizeChange(
        showSize: ShowScreenSize?,
        showOrientation: ExternalOutputOrientation,
        active: ExternalOutputCustomSize?
    ) -> ShowScreenSize?? {
        guard showOrientation == .landscape else { return .none }
        let current = active.map { ShowScreenSize($0) }
        return current == showSize ? .none : .some(showSize)
    }

    /// Makes the output take a Show's own screen size. Saves the shape as one of
    /// this phone's custom sizes when it is not there yet (a Show from another
    /// device). Posts `didChangeNotification` only on a real change.
    static func applyShowScreenSize(_ size: ShowScreenSize?) {
        if let size {
            useCustomSize(width: size.width, height: size.height)
        } else {
            selectedCustomSizeID = nil
        }
    }
}
