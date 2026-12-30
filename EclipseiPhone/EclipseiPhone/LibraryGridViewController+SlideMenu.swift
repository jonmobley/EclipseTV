//
//  LibraryGridViewController+SlideMenu.swift
//  EclipseiPhone
//
//  A designed slide's own lines in its card menu: Edit Slide… and Duplicate
//  Slide. Other pictures get neither.
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

extension LibraryGridViewController {

    /// Edit Slide… and Duplicate Slide for a designed slide, else nothing.
    ///
    /// The check reads only the first bytes of the file and remembers a yes,
    /// so building this for every tile as it scrolls in stays cheap.
    ///
    /// - Parameter item: The tile's picture or video.
    func slideActions(for item: LibraryItemDTO) -> [UIMenuElement] {
        guard !item.isVideo, item.isAvailable != false,
              SlideCards.hasDesign(id: item.id) else { return [] }
        let edit = UIAction(
            title: "Edit Slide…",
            image: UIImage(systemName: ThumbnailTypeIcon.slide.systemName)
        ) { [weak self] _ in
            self?.onRequestEditSlide?(item.id)
        }
        let duplicate = UIAction(
            title: "Duplicate Slide",
            image: UIImage(systemName: "plus.square.on.square")
        ) { [weak self] _ in
            self?.onRequestDuplicateSlide?(item.id)
        }
        return [edit, duplicate]
    }
}
