//
//  ScreensStillLoader.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// Fetches the small pictures shown beside screens and menu items, and keeps
/// them in memory. Files on Eclipse Screens need no passcode.
@MainActor
enum ScreensStillLoader {

    /// The size pictures are drawn at in a row (16:9).
    static let rowSize = CGSize(width: 71, height: 40)

    private static let cache: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.countLimit = 80
        return cache
    }()

    /// The picture already fetched for `url`, if any.
    static func cached(_ url: URL) -> UIImage? {
        cache.object(forKey: url as NSURL)
    }

    /// Fetches the picture at `url`, scaled down to row size.
    static func load(_ url: URL) async -> UIImage? {
        if let image = cached(url) { return image }
        guard let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let full = UIImage(data: data),
              let small = await full.byPreparingThumbnail(
                ofSize: CGSize(width: rowSize.width * 3, height: rowSize.height * 3))
        else { return nil }
        cache.setObject(small, forKey: url as NSURL)
        return small
    }

    /// A black 16:9 box with a glyph, for a row whose picture is missing or still loading.
    static func placeholder(symbol: String) -> UIImage {
        UIGraphicsImageRenderer(size: rowSize).image { context in
            UIColor.black.setFill()
            context.fill(CGRect(origin: .zero, size: rowSize))
            let config = UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)
            guard let glyph = UIImage(systemName: symbol, withConfiguration: config)?
                .withTintColor(.gray, renderingMode: .alwaysOriginal) else { return }
            glyph.draw(at: CGPoint(
                x: (rowSize.width - glyph.size.width) / 2,
                y: (rowSize.height - glyph.size.height) / 2))
        }
    }

    /// A picture fitted (filled, centred) into the 16:9 row box.
    static func rowImage(_ image: UIImage) -> UIImage {
        UIGraphicsImageRenderer(size: rowSize).image { context in
            UIColor.black.setFill()
            context.fill(CGRect(origin: .zero, size: rowSize))
            let scale = max(rowSize.width / image.size.width, rowSize.height / image.size.height)
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            image.draw(in: CGRect(
                x: (rowSize.width - size.width) / 2, y: (rowSize.height - size.height) / 2,
                width: size.width, height: size.height))
        }
    }
}

extension UITableViewCell {

    /// Shows a screen or menu item row: name, a line under it, and its picture
    /// (fetched if needed; the cell is filled in when it arrives).
    @MainActor
    func configureScreensRow(
        title: String, detail: String?, stillURL: URL?, placeholderSymbol: String
    ) {
        var config = defaultContentConfiguration()
        config.text = title
        config.secondaryText = detail
        config.secondaryTextProperties.color = .secondaryLabel
        config.imageProperties.cornerRadius = 6
        config.imageProperties.reservedLayoutSize = ScreensStillLoader.rowSize
        if let stillURL, let image = ScreensStillLoader.cached(stillURL) {
            config.image = ScreensStillLoader.rowImage(image)
        } else {
            config.image = ScreensStillLoader.placeholder(symbol: placeholderSymbol)
        }
        contentConfiguration = config
        tag = stillURL?.hashValue ?? 0
        guard let stillURL, ScreensStillLoader.cached(stillURL) == nil else { return }
        let expected = tag
        Task { @MainActor [weak self] in
            guard let image = await ScreensStillLoader.load(stillURL),
                  let self, self.tag == expected,
                  var config = self.contentConfiguration as? UIListContentConfiguration
            else { return }
            config.image = ScreensStillLoader.rowImage(image)
            self.contentConfiguration = config
        }
    }
}
