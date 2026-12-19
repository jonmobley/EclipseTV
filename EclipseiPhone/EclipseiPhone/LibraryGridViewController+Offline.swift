//
//  LibraryGridViewController+Offline.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Offline Add / Browse Helpers

extension LibraryGridViewController {

    /// Confirms deletion. Works linked or not: unlinked, the Apple TV's copy is
    /// deleted the next time an EclipseTV links.
    func confirmDelete(id: String, name: String) {
        let isPending = PendingUploadStore.shared.contains(id: id)
        let message = Self.libraryDeleteMessage(
            isPending: isPending, isLinked: connectionManager.canSendLibraryCommands
        )
        let alert = UIAlertController(title: "Delete?", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak self] _ in
            self?.performDelete(id: id)
        })
        present(alert, animated: true)
    }

    /// Deletes an item. Queued items are removed locally and dropped from the upload
    /// queue; a delete is still sent to the TV in case it already has the item.
    /// With no EclipseTV linked, the item is deleted here and from the TV later.
    func performDelete(id: String) {
        let wasPending = PendingUploadStore.shared.contains(id: id)
        let sent = connectionManager.sendDeleteRequest(id: id)
        if sent || wasPending {
            endLiveIfDeleting(mediaId: id)
        }
        if wasPending {
            store.removeLocalItem(id: id)
        } else if sent {
            // TV will confirm via manifest; drop album membership immediately.
            LocalAlbumStore.shared.removeItemFromAllAlbums(itemId: id)
            SlideshowStore.shared.removeItemFromAllSlideshows(itemId: id)
        }
        if sent || wasPending {
            clearPerItemSettings(id: id)
            Haptics.impactLight()
        } else {
            // No EclipseTV linked: delete it here now; the TV's copy goes the
            // next time it links (`PendingTVDeleteStore`).
            endLiveIfDeleting(mediaId: id)
            store.removeItemUntilTVLinks(id: id)
            clearPerItemSettings(id: id)
            Haptics.impactLight()
        }
    }

    private func clearPerItemSettings(id: String) {
        MediaFitSettings.clear(forId: id)
        MediaFramingStore.clear(forId: id)
        MediaNoteStore.clear(forId: id)
        MediaTitleStore.clear(forId: id)
    }

    /// Ends program output for a library item that is about to be deleted.
    ///
    /// PDF delete already stops its overlay before removing the document; media deleted
    /// while live left the audience on a file the phone no longer had. Clearing the
    /// selection first lets `currentSourceProvider` fall back to Screensaver instead of
    /// handing the deleted item back. Must run before `removeLocalItem`, which drops
    /// `currentId` without notifying.
    func endLiveIfDeleting(mediaId id: String) {
        guard store.currentId == id else { return }
        store.updateCurrentId(nil)
        ExternalDisplayManager.shared.endDeletedLibraryItem()
        syncScreensaverFallbackLiveSelection()
        reloadGridIfSafe()
        refreshLiveHeader()
    }

    /// Selects an item as live without the EclipseTV app (AirPlay remember / push).
    func presentOfflineLive(for item: LibraryItemDTO, videoStartsPaused: Bool = false) {
        if item.isVideo {
            if let localURL = LocalMediaStore.shared.localURL(forId: item.id) {
                PresentationPrewarmer.shared.prewarm(url: localURL)
            }
        } else {
            PresentationPrewarmer.shared.clear()
        }
        let startAt = item.isVideo ? (VideoResumeStore.shared.position(for: item.id) ?? 0) : 0
        if item.isVideo { VideoResumeStore.shared.clear(for: item.id) }
        let thumbnail = store.thumbnail(for: item.id)
        let source = PresentationSource.forLibraryItem(
            item, thumbnail: thumbnail, startAt: startAt
        )
        store.updateCurrentId(item.id)
        ExternalDisplayManager.shared.present(
            videoStartsPaused ? source.pausingVideo(at: startAt) : source
        )
        Haptics.impactLight()
    }

    /// Fullscreen Preview of a local full-res copy (⋯ Preview, or tap when locked
    /// / disconnected without Practice Mode).
    ///
    /// Videos use system `AVPlayerViewController` chrome; images use the swipe gallery.
    func presentLocalPreview(for item: LibraryItemDTO) {
        presentLocalPreview(for: item, in: displayItems)
    }

    /// Add note / Edit note action for still tiles.
    func noteAction(for item: LibraryItemDTO) -> UIAction {
        UIAction(
            title: MediaNoteStore.menuTitle(forId: item.id),
            image: UIImage(systemName: "note.text")
        ) { [weak self] _ in
            self?.presentNoteComposer(forId: item.id)
        }
    }

    /// Opens the note composer for a still. On iPad it floats over the grid, so
    /// the preview in the leading column stays visible.
    func presentNoteComposer(forId id: String) {
        presentMediaNoteComposer(forId: id, anchor: gridHost)
    }

    /// Presents Preview for `item` among `neighbors` (images swipe; video is modal).
    func presentLocalPreview(for item: LibraryItemDTO, in neighbors: [LibraryItemDTO]) {
        guard let url = LocalMediaStore.shared.localURL(forId: item.id) else {
            let alert = UIAlertController(
                title: "Can't Preview",
                message: "No local copy on this phone. Add the item from Photos first.",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            present(alert, animated: true)
            return
        }

        if item.isVideo {
            presentLocalVideoPreview(
                fileURL: url,
                isMuted: item.isMuted ?? false,
                isLooping: item.isLooping ?? false
            )
            return
        }

        if isShowMode, presentShowPreviewGallery(startingAt: item.id) {
            return
        }

        guard !isPreviewAlreadyOpen else { return }
        let previewable = LocalMediaPreviewViewController.imagePreviewableItems(from: neighbors)
        guard let index = previewable.firstIndex(where: { $0.id == item.id }) else {
            let alert = UIAlertController(
                title: "Can't Preview",
                message: "No local copy on this phone. Add the item from Photos first.",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            present(alert, animated: true)
            return
        }

        Haptics.impactLight()
        let preview = LocalMediaPreviewViewController(items: previewable, startIndex: index)
        preview.onDismiss = { [weak self] id in
            self?.revealShowMember(id: id)
        }
        preview.optionsMenuProvider = { [weak self] context in
            self?.previewOptionsMenu(context)
        }
        present(preview, animated: true)
    }

    /// Modal system-player Preview for a local video file.
    func presentLocalVideoPreview(
        fileURL: URL,
        isMuted: Bool = false,
        isLooping: Bool = false,
        startAt: TimeInterval = 0,
        onDismiss: ((TimeInterval) -> Void)? = nil
    ) {
        guard !isPreviewAlreadyOpen else { return }
        AudioAmbientPolicy.applyYieldIfNeeded(
            for: PresentationSource.video(fileURL, isLooping: isLooping, isMuted: isMuted)
        )
        Haptics.impactLight()
        let preview = LocalVideoPreviewViewController(
            fileURL: fileURL,
            isMuted: isMuted,
            isLooping: isLooping,
            startAt: startAt
        )
        preview.onDismiss = onDismiss
        present(preview, animated: true)
    }

    /// Phone Preview for Background (⋯ Preview, or tap when locked / disconnected).
    func presentLogoPhonePreview() {
        guard let url = LogoStore.shared.fileURL else {
            onChooseLogo?()
            return
        }
        if isShowMode, presentShowPreviewGallery(startingAt: ShowToolToken.logo) {
            return
        }
        presentPhonePreview(
            id: ShowToolToken.logo, fileURL: url, isVideo: false
        )
    }

    /// Phone Preview for Screensaver (⋯ Preview, or tap when locked / disconnected).
    func presentScreensaverPhonePreview() {
        guard let source = ScreensaverStore.shared.presentationSource else { return }
        if isShowMode, presentShowPreviewGallery(startingAt: ShowToolToken.screensaver) {
            return
        }
        switch source.content {
        case .image(let url, _, _):
            presentPhonePreview(
                id: ShowToolToken.screensaver, fileURL: url, isVideo: false
            )
        case .screensaver(let url, _), .video(let url, _, _):
            presentPhonePreview(
                id: ShowToolToken.screensaver, fileURL: url, isVideo: true
            )
        case .camera, .ptzCamera, .web, .webVideo, .pdf, .black, .countdown, .prompter, .unavailable:
            break
        }
    }

    /// Single-item Preview for Show tools, framed to Display Mode with aspect-fill.
    ///
    /// Matches tile / AirPlay framing: landscape Screensaver art fills a Vertical
    /// 9:16 panel (cropped) instead of letterboxing on the phone.
    func presentPhonePreview(id: String, fileURL: URL, isVideo: Bool) {
        guard !isPreviewAlreadyOpen else { return }
        Haptics.impactLight()
        let preview = DisplayModeMediaPreviewViewController(
            fileURL: fileURL,
            isVideo: isVideo,
            usesSeamlessLoop: isVideo && id == ShowToolToken.screensaver
        )
        present(preview, animated: true)
    }

    func presentNotConnectedAlert() {
        let alert = UIAlertController(
            title: "Apple TV Not Linked",
            message: "This action needs a link to the Eclipse app on Apple TV (Pairing Code). "
                + "AirPlay alone is enough to present, but not for this.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Connect…", style: .default) { [weak self] _ in
            self?.onRequestEclipseTVConnect?()
        })
        present(alert, animated: true)
    }
}
