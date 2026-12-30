//
//  SlideDesign+Checked.swift
//  EclipseiPhone
//
//  Description: Makes a slide design that was read from a file safe to
//               draw. A design can arrive inside a picture from another
//               Mac or a shared show, so nothing in it is taken on trust:
//               too many elements, wild sizes, very long text and pictures
//               that are not small PNG or JPEG files are cut back or dropped.
//  Thread Safety: Value-type helpers - safe from any thread.
//

import Foundation
import ImageIO

extension SlideDesign {

    // MARK: - Constants

    /// Longest text one text box may hold, in characters.
    static let maximumTextLength = 2000
    /// Largest side of a picture kept in a design, in pixels.
    static let maximumPictureSide = 4096
    /// Largest picture file kept in a design, in bytes.
    static let maximumPictureBytes = 40 * 1024 * 1024

    // MARK: - Public Interface

    /// This design held to its limits, or nil when it was written by a
    /// newer Eclipse than this one.
    func checked() -> SlideDesign? {
        guard version <= Self.currentVersion else { return nil }
        var design = self
        design.elements = elements
            .filter { $0.kind != .picture || Self.isAllowedPicture($0.pictureData) }
            .prefix(Self.maximumElements)
            .map { element in
                var element = element
                element.clamp()
                element.text = String(element.text.prefix(Self.maximumTextLength))
                if element.kind != .picture { element.pictureData = nil }
                return element
            }
        return design
    }

    // MARK: - Private Helpers

    /// Whether picture bytes are a PNG or JPEG of a sensible size. Reads the
    /// picture's header only; nothing is decoded.
    private static func isAllowedPicture(_ data: Data?) -> Bool {
        guard let data, data.count <= maximumPictureBytes,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source) as String?,
              ["public.png", "public.jpeg"].contains(type),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else { return false }
        return width > 0 && height > 0 && max(width, height) <= maximumPictureSide
    }
}
