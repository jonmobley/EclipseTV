//
//  SlideCards.swift
//  EclipseiPhone
//
//  Finds designed slides among a Show's pictures and reads their designs. A
//  designed slide is an ordinary PNG whose design travels inside the file, so
//  the Mac and the iPhone can both open it again.
//  Thread Safety: Main actor only.
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - SlideCards

/// Reads and files designed slides.
@MainActor
enum SlideCards {

    // MARK: - Properties

    /// Picture ids already found to hold a design. A file never changes under
    /// its id (an edit saves a new picture), so a yes stays a yes.
    private static var known: Set<String> = []

    // MARK: - Reading

    /// Whether a picture is a designed slide that can be opened again.
    /// - Parameter id: The picture's library id.
    static func hasDesign(id: String) -> Bool {
        if known.contains(id) { return true }
        guard id.lowercased().hasSuffix(".png"),
              let url = LocalMediaStore.shared.localURL(forId: id),
              SlideDesignFile.hasDesign(at: url) else { return false }
        known.insert(id)
        return true
    }

    /// The design a picture was made from, checked for sane sizes.
    /// - Parameter id: The picture's library id.
    static func design(forId id: String) -> SlideDesign? {
        guard let url = LocalMediaStore.shared.localURL(forId: id) else { return nil }
        return SlideDesignFile.design(at: url)?.checked()
    }

    // MARK: - Writing

    /// Writes a slide's PNG where the import code can pick it up.
    /// - Parameter data: The PNG, design included.
    /// - Returns: A new `slide_….png` in the temporary folder.
    static func writeTemporary(_ data: Data) -> URL? {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("slide_\(UUID().uuidString).png")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    /// Gives a new slide the name other devices show for it.
    /// - Parameters:
    ///   - id: The picture's library id.
    ///   - name: The slide's name (its first words).
    static func setSyncedName(_ name: String, forId id: String) {
        guard var record = ImportedMediaStore.shared.record(id: id) else { return }
        record.displayName = name
        ImportedMediaStore.shared.upsert(record)
    }

    /// Copies what a person set on one card (title, note, Fit or Fill,
    /// framing) to the picture that takes its place.
    static func copySettings(from old: String, to new: String) {
        if let title = MediaTitleStore.title(forId: old) { MediaTitleStore.setTitle(title, forId: new) }
        if let note = MediaNoteStore.note(forId: old) { MediaNoteStore.setNote(note, forId: new) }
        MediaFitSettings.setMode(MediaFitSettings.mode(forId: old), forId: new)
        if let framing = MediaFramingStore.framing(forId: old) { MediaFramingStore.set(framing, forId: new) }
    }

    /// A copy of a slide's file without its design, for sharing outside
    /// Eclipse. Returns the file itself when it holds no design.
    /// - Parameter url: The picture file.
    nonisolated static func exportCopy(of url: URL) -> URL {
        guard SlideDesignFile.hasDesign(at: url) else { return url }
        let copy = FileManager.default.temporaryDirectory
            .appendingPathComponent("export_\(UUID().uuidString).png")
        do {
            try FileManager.default.copyItem(at: url, to: copy)
            SlideDesignFile.removeDesign(at: copy)
            return copy
        } catch {
            return url
        }
    }
}
