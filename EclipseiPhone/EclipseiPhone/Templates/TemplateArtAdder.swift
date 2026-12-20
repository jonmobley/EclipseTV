//
//  TemplateArtAdder.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//
//  Description: Puts a Templates picture into the user's own things: a frame
//               into both camera frame lists, a background as the Background.
//               Templates is a shelf: nothing here selects a frame or puts
//               anything on the TV by itself.
//  Thread Safety: Main actor only.
//

import UIKit

// MARK: - TemplateAddRules

/// The rules for adding, with no stores involved (unit tested).
enum TemplateAddRules {

    /// Why a frame cannot be added.
    enum FrameBlock: Equatable {
        /// That shape's list is full.
        case full(ExternalOutputOrientation)
    }

    /// Whether a frame (one picture per shape) fits. Both must fit or neither is added,
    /// so a frame is never there in one Display Mode and missing in the other.
    static func frameBlock(
        landscapeCount: Int,
        verticalCount: Int,
        limit: Int
    ) -> FrameBlock? {
        if landscapeCount >= limit { return .full(.landscape) }
        if verticalCount >= limit { return .full(.portrait) }
        return nil
    }

    /// The frame ids to remember for an item: only those still in the library.
    static func liveFrameIds(_ saved: [String], stillThere: (UUID) -> Bool) -> [UUID] {
        saved.compactMap(UUID.init(uuidString:)).filter(stillThere)
    }
}

// MARK: - TemplateArtAdder

/// Adds catalog art and remembers which frames came from which item.
@MainActor
final class TemplateArtAdder {

    static let shared = TemplateArtAdder()

    /// Posted after an item is added, so open Templates screens redraw their marks.
    static let didChangeNotification = Notification.Name("TemplateArtAdder.didChange")

    enum AddError: Error, Equatable {
        case full(ExternalOutputOrientation)
        case missingArt

        /// Alert title and message.
        @MainActor var alert: (title: String, message: String) {
            switch self {
            case .full(let orientation):
                return (
                    "Frame Library Full",
                    "Remove a \(orientation.rawValue) frame before adding more "
                        + "(max \(CameraFrameStore.maxFrameCount) per mode)."
                )
            case .missingArt:
                return ("Couldn't Add", "This template's picture could not be opened.")
            }
        }
    }

    private let defaults: UserDefaults
    private static let ledgerKey = "EclipseTV.templates.addedFrameIds"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: - Frames

    /// Whether this frame item is in the camera's frames now (added and not deleted since).
    func isFrameAdded(_ item: TemplateArtItem) -> Bool {
        !liveFrameIds(for: item).isEmpty
    }

    /// Adds the item's Landscape and Vertical pictures to their frame lists, named
    /// after the item. Does not switch any frame on.
    func addFrame(_ item: TemplateArtItem) -> Result<Void, AddError> {
        let store = CameraFrameStore.shared
        if let block = TemplateAddRules.frameBlock(
            landscapeCount: store.frameCount(in: .landscape),
            verticalCount: store.frameCount(in: .portrait),
            limit: CameraFrameStore.maxFrameCount
        ), case .full(let orientation) = block {
            return .failure(.full(orientation))
        }
        var pictures: [(ExternalOutputOrientation, UIImage)] = []
        for orientation in ExternalOutputOrientation.allCases {
            guard let image = TemplateArtLibrary.image(for: item, orientation: orientation) else {
                return .failure(.missingArt)
            }
            pictures.append((orientation, image))
        }
        var ids: [UUID] = []
        for (orientation, image) in pictures {
            guard let id = store.add(image, orientation: orientation, name: item.addedFrameName) else {
                ids.forEach(store.remove)
                return .failure(.missingArt)
            }
            ids.append(id)
        }
        var ledger = ledger()
        ledger[item.id] = ids.map(\.uuidString)
        defaults.set(ledger, forKey: Self.ledgerKey)
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
        return .success(())
    }

    private func ledger() -> [String: [String]] {
        defaults.dictionary(forKey: Self.ledgerKey) as? [String: [String]] ?? [:]
    }

    private func liveFrameIds(for item: TemplateArtItem) -> [UUID] {
        TemplateAddRules.liveFrameIds(ledger()[item.id] ?? []) {
            CameraFrameStore.shared.contains($0)
        }
    }

    // MARK: - Backgrounds

    /// Makes the item the Background, replacing the current one. The picture used is
    /// the one for the Display Mode that is on. Callers confirm first: if the
    /// Background is on the TV, this changes what the TV shows.
    func useAsBackground(_ item: TemplateArtItem) -> Result<Void, AddError> {
        guard let image = TemplateArtLibrary.image(
            for: item, orientation: ExternalOutputSettings.orientation
        ) else {
            return .failure(.missingArt)
        }
        LogoStore.shared.save(image)
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
        return .success(())
    }
}
