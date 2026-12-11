//
//  LibraryGridViewController+ShowScreenSize.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Per-Show Screen Size

/// Screen Size (Settings → Display Mode) belongs to the open Show, like Orientation.
///
/// `ExternalOutputSettings.selectedCustomSizeID` still shapes the output, so
/// everything that reads `outputAspectRatio` is unchanged. This keeps it in step
/// with the open Show: opening a Show sets it from the Show, and picking a size
/// in Settings saves it to the Show.
extension LibraryGridViewController {

    /// Makes the output take the open Show's own screen size, if it differs.
    ///
    /// Runs when a Show opens and when the Show store changes (another device
    /// changed the size). A Vertical Show changes nothing.
    func applyOpenShowScreenSize() {
        guard let id = openShowId,
              let album = LocalAlbumStore.shared.album(id: id),
              case .some(let size) = ExternalOutputSettings.screenSizeChange(
                  showSize: album.screenSize,
                  showOrientation: album.orientation,
                  active: ExternalOutputSettings.activeCustomSize
              )
        else { return }
        isApplyingShowScreenSize = true
        ExternalOutputSettings.applyShowScreenSize(size)
        isApplyingShowScreenSize = false
        // If the screen offers exactly this size, send it.
        ExternalDisplayManager.shared.refreshScreenSignal()
    }

    /// Saves the size the user just picked in Settings to the open Show.
    func saveScreenSizeToOpenShow() {
        guard !isApplyingShowScreenSize,
              let id = openShowId,
              let album = LocalAlbumStore.shared.album(id: id),
              album.orientation == .landscape,
              ExternalOutputSettings.orientation == .landscape
        else { return }
        LocalAlbumStore.shared.setScreenSize(
            ExternalOutputSettings.activeCustomSize.map { ShowScreenSize($0) },
            albumId: id
        )
    }

    /// One-time step for the build that made Screen Size per Show. Before it, one
    /// custom size shaped every Landscape Show. The Landscape Show opened most
    /// recently keeps that size; every other Show starts as standard.
    func migrateScreenSizeToShowsIfNeeded() {
        let key = "EclipseTV.output.showScreenSizeMigrated"
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: key) else { return }
        defaults.set(true, forKey: key)
        let store = LocalAlbumStore.shared
        guard let selectedID = ExternalOutputSettings.selectedCustomSizeID,
              let size = ExternalOutputSettings.customSizes.first(where: { $0.id == selectedID }),
              let show = store.albums
                .filter({ $0.orientation == .landscape && $0.lastOpenedAt != nil })
                .max(by: { ($0.lastOpenedAt ?? .distantPast) < ($1.lastOpenedAt ?? .distantPast) }),
              show.screenSize == nil
        else { return }
        store.setScreenSize(ShowScreenSize(size), albumId: show.id)
    }
}
