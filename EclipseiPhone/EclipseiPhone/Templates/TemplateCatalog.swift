//
//  TemplateCatalog.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//
//  Description: The list of ready-made art shown in Templates: themes
//               (Everyday, Birthday…) holding camera frames and backgrounds.
//               Text cards are not listed here; they come from
//               `OverlayCardTemplate.all`.
//  Thread Safety: Value types - safe from any thread.
//

import UIKit

// MARK: - TemplateKind

/// What a Templates item is. The same words are used on the Mac.
enum TemplateKind: String, Codable, CaseIterable, Identifiable {
    case textCard
    case frame
    case background

    var id: String { rawValue }

    /// Chip label.
    var label: String {
        switch self {
        case .textCard: return "Text Cards"
        case .frame: return "Camera Frames"
        case .background: return "Backgrounds"
        }
    }
}

// MARK: - TemplateArtItem

/// One ready-made picture: a camera frame or a background, in both screen shapes.
struct TemplateArtItem: Codable, Identifiable, Hashable {
    /// Stable id, e.g. `everyday.frame.corners`. Never reused for different art.
    let id: String
    /// `.frame` or `.background`.
    let kind: TemplateKind
    /// Name people see, and the name an added frame gets.
    let name: String
    /// File name of the 16:9 picture.
    let landscape: String
    /// File name of the 9:16 picture.
    let vertical: String
    /// Whether words are painted into the art. Optional so older lists still read.
    let hasWords: Bool?
    /// The name an added frame gets when it should say more than `name`
    /// ("Birthday · Corners": the camera lists frames from every theme together).
    var frameName: String? = nil

    /// What an added camera frame is called.
    var addedFrameName: String { frameName ?? name }

    /// The file for a screen shape.
    func fileName(for orientation: ExternalOutputOrientation) -> String {
        orientation == .landscape ? landscape : vertical
    }
}

// MARK: - TemplateTheme

/// A themed kit: every item shares one look.
struct TemplateTheme: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    /// Cover picture file name, if the theme has one.
    let cover: String?
    let items: [TemplateArtItem]

    /// Items of one kind, in list order.
    func items(of kind: TemplateKind) -> [TemplateArtItem] {
        items.filter { $0.kind == kind }
    }

    init(id: String, name: String, cover: String?, items: [TemplateArtItem]) {
        self.id = id
        self.name = name
        self.cover = cover
        self.items = items
    }

    /// An item this build cannot read (a kind added later) is skipped, so one new
    /// kind in a downloaded list never hides the rest of the theme.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        cover = try c.decodeIfPresent(String.self, forKey: .cover)
        items = try c.decode([Lossy].self, forKey: .items).compactMap(\.item)
    }

    private struct Lossy: Decodable {
        let item: TemplateArtItem?
        init(from decoder: Decoder) throws {
            item = try? TemplateArtItem(from: decoder)
        }
    }
}

// MARK: - TemplateCatalog

/// Every theme the app can show.
struct TemplateCatalog: Codable, Equatable {

    /// Format number; a list with a higher number than this build knows is ignored.
    static let supportedVersion = 1

    let version: Int
    let themes: [TemplateTheme]

    static let empty = TemplateCatalog(version: supportedVersion, themes: [])

    /// The themes that ship inside the app (Everyday).
    static let builtIn: TemplateCatalog = {
        guard let url = Bundle.main.url(forResource: "TemplateCatalog", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = TemplateCatalog(data: data) else {
            return .empty
        }
        return catalog
    }()

    /// Reads a catalog, dropping anything this build cannot show.
    ///
    /// Items of kind `.textCard` (not art) are dropped, and so is a theme left empty.
    /// - Parameter data: JSON in the catalog format.
    /// - Returns: Nil when the data is unreadable or from a newer format.
    init?(data: Data) {
        guard let raw = try? JSONDecoder().decode(TemplateCatalog.self, from: data),
              raw.version <= Self.supportedVersion else { return nil }
        let themes = raw.themes.compactMap { theme -> TemplateTheme? in
            let art = theme.items.filter { $0.kind != .textCard }
            guard !art.isEmpty else { return nil }
            return TemplateTheme(id: theme.id, name: theme.name, cover: theme.cover, items: art)
        }
        self.init(version: raw.version, themes: themes)
    }

    init(version: Int, themes: [TemplateTheme]) {
        self.version = version
        self.themes = themes
    }

    /// Kinds that have at least one item, in the order the chips show them.
    var artKinds: [TemplateKind] {
        [.frame, .background].filter { kind in
            themes.contains { !$0.items(of: kind).isEmpty }
        }
    }
}

// MARK: - TemplateArtLibrary

/// Finds the picture files for catalog items. Built-in art is in the app bundle.
enum TemplateArtLibrary {

    /// Where a catalog file is on this device, or nil when it is missing.
    static func url(forFile name: String, in bundle: Bundle = .main) -> URL? {
        let file = name as NSString
        return bundle.url(
            forResource: file.deletingPathExtension,
            withExtension: file.pathExtension
        )
    }

    /// The full-size picture for an item in a screen shape.
    static func image(
        for item: TemplateArtItem,
        orientation: ExternalOutputOrientation
    ) -> UIImage? {
        guard let url = url(forFile: item.fileName(for: orientation)) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    private static let thumbnails = NSCache<NSString, UIImage>()

    /// A small copy for grids (long side about 640 px), kept in memory.
    static func thumbnail(
        for item: TemplateArtItem,
        orientation: ExternalOutputOrientation
    ) -> UIImage? {
        let name = item.fileName(for: orientation)
        if let cached = thumbnails.object(forKey: name as NSString) { return cached }
        guard let full = image(for: item, orientation: orientation) else { return nil }
        let scale = 640 / max(full.size.width, full.size.height, 1)
        let size = CGSize(width: full.size.width * scale, height: full.size.height * scale)
        let small = full.preparingThumbnail(of: size) ?? full
        thumbnails.setObject(small, forKey: name as NSString)
        return small
    }
}
