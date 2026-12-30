//
//  iPhoneMainViewController+Slide.swift
//  EclipseiPhone
//
//  Slides made in the slide designer: + ▸ Slide starts a blank one, and a
//  designed slide's card menu opens it again or copies it. A slide is an
//  ordinary PNG picture whose design travels inside the file, so slides made
//  on the Mac open here and the other way round.
//
//  An edit is saved as a new picture that takes the old one's place in the
//  Show. Other devices never re-download a picture they already have, so
//  writing over the old file would leave them on the old slide.
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import SwiftUI
import UIKit

// MARK: - Opening the designer

extension iPhoneMainViewController {

    /// + ▸ Slide: opens the designer on a blank slide shaped like the Show.
    ///
    /// - Parameter showId: The open Show that receives the slide.
    ///
    /// Once a person has saved templates, a chooser comes first: Start Blank
    /// or one of Your Templates.
    func addSlide(toShowId showId: UUID) {
        let isVertical = LocalAlbumStore.shared.album(id: showId)?.orientation == .portrait
        let blank = SlideDesign(blend: TitleSlideBlend.all[0], isVertical: isVertical)
        guard !SlideTemplateStore.shared.templates.isEmpty else {
            startSlide(blank, inShowId: showId)
            return
        }
        guard !isAlreadyOpen(SlideTemplatePickerHostingController.self) else { return }
        weak var host: UIViewController?
        let picker = SlideTemplatePickerView(
            templates: .shared,
            isVertical: isVertical,
            onChoose: { [weak self] design in
                host?.dismiss(animated: true) {
                    self?.startSlide(design ?? blank, inShowId: showId)
                }
            },
            onCancel: { host?.dismiss(animated: true) }
        )
        let controller = SlideTemplatePickerHostingController(rootView: picker)
        controller.modalPresentationStyle = .formSheet
        host = controller
        presentationAnchor.present(controller, animated: true)
    }

    /// Opens the designer on a new slide's starting design.
    private func startSlide(_ start: SlideDesign, inShowId showId: UUID) {
        presentSlideDesigner(start, title: "New Slide", doneTitle: "Add") { [weak self] design in
            guard let self else { return }
            guard let id = self.storeSlide(design, memberOf: showId, ownerShowId: showId) else {
                self.showPresentationToast("Couldn't save the slide.")
                return
            }
            self.libraryViewController.revealAddedShowMember(id: id)
        }
    }

    /// Edit Slide…: opens the designer on the design inside a slide's file.
    ///
    /// - Parameter itemId: The designed slide's picture id.
    func editSlide(itemId: String) {
        guard let design = SlideCards.design(forId: itemId) else {
            showPresentationToast("This slide can't be opened for editing.")
            return
        }
        let showId = libraryViewController.openShowId
        presentSlideDesigner(design, title: "Edit Slide", doneTitle: "Done", editing: itemId) { [weak self] edited in
            guard edited != design else { return }
            self?.replaceSlide(itemId, with: edited, ownerShowId: showId)
        }
    }

    /// Duplicate Slide: a copy of the slide, placed straight after it.
    ///
    /// - Parameter itemId: The designed slide's picture id.
    func duplicateSlide(itemId: String) {
        guard let showId = libraryViewController.openShowId,
              let source = LocalMediaStore.shared.localURL(forId: itemId),
              let data = try? Data(contentsOf: source),
              let copy = SlideCards.writeTemporary(data) else {
            showPresentationToast("Couldn't copy the slide.")
            return
        }
        let thumbnail = TVLibraryStore.shared.thumbnail(for: itemId) ?? UIImage(data: data)
        let id = addMedia(
            localURL: copy, isVideo: false, thumbnail: thumbnail, duration: 0,
            toAlbumId: showId, usesPendingAlbum: false
        )
        if let name = SlideCards.design(forId: itemId)?.cardName {
            SlideCards.setSyncedName(name, forId: id)
        }
        SlideCards.copySettings(from: itemId, to: id)
        LocalAlbumStore.shared.move(itemId: id, after: itemId, inAlbumId: showId)
        libraryViewController.revealAddedShowMember(id: id)
    }

    // MARK: - Private Helpers

    private func presentSlideDesigner(
        _ design: SlideDesign,
        title: String,
        doneTitle: String,
        editing itemId: String? = nil,
        onDone: @escaping (SlideDesign) -> Void
    ) {
        guard !isAlreadyOpen(SlideDesignerHostingController.self) else { return }
        weak var host: UIViewController?
        let screen = SlideDesignerScreen(
            model: SlideDesignerModel(design: design, editingItemID: itemId),
            title: title,
            doneTitle: doneTitle,
            onDone: { design in
                host?.dismiss(animated: true)
                onDone(design)
            },
            onCancel: { host?.dismiss(animated: true) }
        )
        let controller = SlideDesignerHostingController(rootView: screen)
        // Full screen: a sheet's pull-down would fight with dragging things
        // around the slide.
        controller.modalPresentationStyle = .fullScreen
        host = controller
        presentationAnchor.present(controller, animated: true)
    }

    /// Draws a design and files the picture in the library.
    ///
    /// - Parameters:
    ///   - design: The slide.
    ///   - showId: The Show it joins as a card, or nil to file it only.
    ///   - ownerShowId: The Show it belongs to for syncing.
    /// - Returns: The new picture's id, or nil when drawing or writing failed.
    private func storeSlide(_ design: SlideDesign, memberOf showId: UUID?, ownerShowId: UUID?) -> String? {
        guard let data = SlideDesignRenderer.pngData(for: design),
              let file = SlideCards.writeTemporary(data) else { return nil }
        let id = addMedia(
            localURL: file, isVideo: false, thumbnail: UIImage(data: data), duration: 0,
            toAlbumId: showId, ownerShowId: ownerShowId, usesPendingAlbum: false
        )
        SlideCards.setSyncedName(design.cardName, forId: id)
        return id
    }

    /// Saves an edited slide as a new picture in the old one's place.
    private func replaceSlide(_ oldId: String, with design: SlideDesign, ownerShowId: UUID?) {
        guard let newId = storeSlide(design, memberOf: nil, ownerShowId: ownerShowId) else {
            showPresentationToast("Couldn't save the slide.")
            return
        }
        SlideCards.copySettings(from: oldId, to: newId)
        let albums = LocalAlbumStore.shared.albums.filter { $0.itemIds.contains(oldId) }
        for album in albums {
            LocalAlbumStore.shared.replaceItem(oldId, with: newId, inAlbumId: album.id)
        }
        moveLive(from: oldId, to: newId)
        retireSlide(oldId)
        libraryViewController.reloadLibraryGrid()
        libraryViewController.refreshLiveHeader()
    }

    /// When the edited slide is what the audience sees, shows the new picture
    /// in its place.
    ///
    /// With an Apple TV linked the new file still has to travel there, so the
    /// TV keeps the old picture until the card is tapped again.
    private func moveLive(from oldId: String, to newId: String) {
        let store = TVLibraryStore.shared
        guard store.currentId == oldId, !isConnected(),
              let item = store.item(id: newId) else { return }
        store.updateCurrentId(newId)
        let manager = ExternalDisplayManager.shared
        guard !manager.isOverlayLive, !manager.isJoinedLive else { return }
        manager.present(.forLibraryItem(item, thumbnail: store.thumbnail(for: newId)))
    }

    /// Deletes the picture an edit replaced, unless something still uses it
    /// (another Show, a slideshow, or the Apple TV's live picture).
    private func retireSlide(_ oldId: String) {
        let inShow = LocalAlbumStore.shared.albums.contains { $0.itemIds.contains(oldId) }
        let inSlideshow = SlideshowStore.shared.slideshows.contains { $0.itemIds.contains(oldId) }
        guard !inShow, !inSlideshow, TVLibraryStore.shared.currentId != oldId else { return }
        libraryViewController.performDelete(id: oldId)
    }
}

// MARK: - SlideDesignerHostingController

/// Named host so a second tap does not stack another designer.
final class SlideDesignerHostingController: UIHostingController<SlideDesignerScreen> {}

// MARK: - SlideTemplatePickerHostingController

/// Named host so a second tap on Slide does not stack another chooser.
final class SlideTemplatePickerHostingController: UIHostingController<SlideTemplatePickerView> {}
