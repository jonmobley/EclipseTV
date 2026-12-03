//
//  EclipseSyncController+CardNotes.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation

extension EclipseSyncController {

    /// Queues the record that carries the note for `id` after the user edited or
    /// removed it: the MediaItem for a photo or video, the card's own record for a
    /// website, PDF, slideshow, countdown or poll. Prompter notes stay on the phone.
    ///
    /// Only user edits call this. A note arriving from iCloud goes straight into
    /// `MediaNoteStore` and never through here, so it cannot bounce back.
    @MainActor
    func scheduleNoteSave(forId id: String) {
        backend.scheduleMediaPrefsSave(libraryId: id)
        guard let uuid = UUID(uuidString: id) else { return }
        if WebPageStore.shared.page(id: uuid) != nil {
            backend.scheduleWebPageSave(id: uuid)
        } else if SlideshowStore.shared.slideshow(id: uuid) != nil {
            backend.scheduleSlideshowSave(id: uuid)
        } else if CountdownStore.shared.countdown(id: uuid) != nil {
            backend.scheduleCountdownSave(id: uuid)
        } else if LivePollStore.shared.poll(id: uuid) != nil {
            backend.scheduleLivePollSave(id: uuid)
        } else if PDFStore.shared.documents.contains(where: { $0.id == uuid }) {
            backend.schedulePDFSave(id: uuid)
        }
    }
}
