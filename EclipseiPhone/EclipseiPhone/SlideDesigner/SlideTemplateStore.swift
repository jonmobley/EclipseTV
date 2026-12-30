//
//  SlideTemplateStore.swift
//  EclipseiPhone
//
//  Slide designs a person saved to start new slides from. Each template is
//  one small JSON file in Application Support, kept on this iPhone or iPad
//  (the Mac keeps its own; templates do not sync).
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Combine
import Foundation

// MARK: - SavedSlideTemplate

/// A slide design saved under a name.
struct SavedSlideTemplate: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var design: SlideDesign
}

// MARK: - SlideTemplateStore

/// Loads, saves and deletes a person's slide templates.
///
/// Thread Safety: Main actor only.
@MainActor
final class SlideTemplateStore: ObservableObject {

    // MARK: - Constants

    private static let folderName = "SlideTemplates"
    private static let fileExtension = "json"

    // MARK: - Shared Instance

    static let shared = SlideTemplateStore()

    // MARK: - Properties

    /// Saved templates, oldest first.
    @Published private(set) var templates: [SavedSlideTemplate] = []

    private let folder: URL

    // MARK: - Initialization

    /// - Parameter folder: Where templates live (Application Support when nil).
    init(folder: URL? = nil) {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        self.folder = folder ?? support.appendingPathComponent(Self.folderName, isDirectory: true)
        templates = load()
    }

    // MARK: - Public Interface

    /// Saves a design as a template.
    /// - Parameters:
    ///   - design: The slide.
    ///   - name: The template's name; the slide's first words when blank.
    /// - Returns: The saved template, or nil when it could not be written.
    @discardableResult
    func save(_ design: SlideDesign, named name: String) -> SavedSlideTemplate? {
        let tidy = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let template = SavedSlideTemplate(name: tidy.isEmpty ? design.cardName : tidy, design: design)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try JSONEncoder().encode(template).write(to: file(for: template.id), options: .atomic)
        } catch {
            return nil
        }
        templates.append(template)
        return template
    }

    /// Deletes a template. Slides already made from it are not touched.
    /// - Parameter id: The template.
    func delete(_ id: UUID) {
        try? FileManager.default.removeItem(at: file(for: id))
        templates.removeAll { $0.id == id }
    }

    // MARK: - Private Helpers

    private func file(for id: UUID) -> URL {
        folder.appendingPathComponent(id.uuidString).appendingPathExtension(Self.fileExtension)
    }

    private func load() -> [SavedSlideTemplate] {
        let keys: [URLResourceKey] = [.creationDateKey]
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: keys
        ) else { return [] }
        return files
            .filter { $0.pathExtension == Self.fileExtension }
            .compactMap { url -> (Date, SavedSlideTemplate)? in
                guard let data = try? Data(contentsOf: url),
                      var template = try? JSONDecoder().decode(SavedSlideTemplate.self, from: data),
                      let design = template.design.checked() else { return nil }
                template.design = design
                let made = (try? url.resourceValues(forKeys: Set(keys)).creationDate) ?? .distantPast
                return (made, template)
            }
            .sorted { $0.0 < $1.0 }
            .map(\.1)
    }
}
