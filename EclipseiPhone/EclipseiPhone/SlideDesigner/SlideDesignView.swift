//
//  SlideDesignView.swift
//  EclipseiPhone
//
//  Description: Draws a slide design (background colours, then each element
//               back to front) at any size, and turns one into the picture
//               file a card shows, with the design kept inside it.
//  Thread Safety: Main thread only - SwiftUI view and its renderer.
//

import UIKit
import SwiftUI

// MARK: - SlideDesignView

/// One designed slide, filling whatever space it is given.
///
/// Thread Safety: Main thread only.
struct SlideDesignView: View {

    // MARK: - Constants

    private enum Metric {
        static let glowOpacity = 0.75
        static let glowCenter = UnitPoint(x: 0.78, y: 0.18)
        static let glowRadius: CGFloat = 0.62
        static let textShrink: CGFloat = 0.3
        static let shadowOpacity = 0.3
        static let shadowRadius: CGFloat = 0.012
        static let roundedCorner: CGFloat = 0.04
    }

    // MARK: - Properties

    let design: SlideDesign

    // MARK: - Body

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                backdrop(size: geo.size)
                ForEach(design.elements) { element in
                    let frame = element.frame(in: geo.size)
                    drawing(of: element, slideHeight: geo.size.height)
                        .frame(width: frame.width, height: frame.height)
                        .opacity(element.opacity)
                        .offset(x: frame.minX, y: frame.minY)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .clipped()
        }
    }

    // MARK: - Private Helpers

    @ViewBuilder
    private func backdrop(size: CGSize) -> some View {
        switch design.background {
        case .blend: blend(size: size)
        case .solid: TitleSlideBlend.color(design.startHex)
        case .clear: Color.clear
        }
    }

    private func blend(size: CGSize) -> some View {
        ZStack {
            LinearGradient(
                colors: [TitleSlideBlend.color(design.startHex), TitleSlideBlend.color(design.endHex)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [TitleSlideBlend.color(design.glowHex).opacity(Metric.glowOpacity), .clear],
                center: Metric.glowCenter,
                startRadius: 0,
                endRadius: max(size.width, size.height) * Metric.glowRadius
            )
            .blendMode(.screen)
        }
    }

    @ViewBuilder
    private func drawing(of element: SlideElement, slideHeight: CGFloat) -> some View {
        switch element.kind {
        case .text:
            text(element, slideHeight: slideHeight)
        case .picture:
            picture(element)
        case .shape:
            shape(element, slideHeight: slideHeight)
        }
    }

    private func text(_ element: SlideElement, slideHeight: CGFloat) -> some View {
        Text(element.text)
            .font(.system(size: slideHeight * element.textSize, weight: element.isBold ? .bold : .medium))
            .foregroundStyle(TitleSlideBlend.color(element.colorHex))
            .multilineTextAlignment(element.alignment.textAlignment)
            .minimumScaleFactor(Metric.textShrink)
            .shadow(color: .black.opacity(Metric.shadowOpacity), radius: slideHeight * Metric.shadowRadius)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: element.alignment.frameAlignment)
    }

    @ViewBuilder
    private func picture(_ element: SlideElement) -> some View {
        if let image = SlidePictureCache.image(for: element) {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: element.pictureFills ? .fill : .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
        }
    }

    @ViewBuilder
    private func shape(_ element: SlideElement, slideHeight: CGFloat) -> some View {
        let fill = TitleSlideBlend.color(element.colorHex)
        switch element.shape {
        case .rectangle:
            Rectangle().fill(fill)
        case .rounded:
            RoundedRectangle(cornerRadius: slideHeight * Metric.roundedCorner, style: .continuous).fill(fill)
        case .circle:
            Circle().fill(fill)
        case .oval:
            Ellipse().fill(fill)
        }
    }
}

// MARK: - SlideTextAlignment Drawing

extension SlideTextAlignment {

    /// How several lines line up with each other.
    var textAlignment: TextAlignment {
        switch self {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }

    /// Where the words sit in their box.
    var frameAlignment: Alignment {
        switch self {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }
}

// MARK: - SlidePictureCache

/// Decoded pictures of slide elements, so dragging does not decode each frame.
///
/// Thread Safety: Main actor only.
@MainActor
enum SlidePictureCache {

    private static let cache: NSCache<NSUUID, UIImage> = {
        let cache = NSCache<NSUUID, UIImage>()
        cache.countLimit = 60
        return cache
    }()

    /// The picture of an element, decoded once per element id.
    /// - Parameter element: A picture element.
    static func image(for element: SlideElement) -> UIImage? {
        let key = element.id as NSUUID
        if let cached = cache.object(forKey: key) { return cached }
        guard let data = element.pictureData, let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }
}

// MARK: - SlideDesignRenderer

/// Turns a slide design into its picture file.
///
/// Thread Safety: Main actor only (`ImageRenderer`).
@MainActor
enum SlideDesignRenderer {

    /// Picture size of a slide for a Landscape Show, in pixels.
    static let landscapeSize = CGSize(width: 1920, height: 1080)
    /// Picture size of a slide for a Vertical Show, in pixels.
    static let verticalSize = CGSize(width: 1080, height: 1920)

    /// The picture size a design is drawn at.
    /// - Parameter design: The design.
    static func size(for design: SlideDesign) -> CGSize {
        design.isVertical ? verticalSize : landscapeSize
    }

    /// Draws a design as a picture.
    /// - Parameters:
    ///   - design: The design.
    ///   - size: Picture size in pixels (the design's own shape when nil).
    static func image(for design: SlideDesign, size: CGSize? = nil) -> UIImage? {
        let size = size ?? self.size(for: design)
        let renderer = ImageRenderer(
            content: SlideDesignView(design: design)
                .frame(width: size.width, height: size.height)
                .environment(\.colorScheme, .dark)
        )
        renderer.scale = 1
        renderer.isOpaque = design.background != .clear
        return renderer.cgImage.map { UIImage(cgImage: $0) }
    }

    /// Draws a design as a PNG that also holds the design.
    /// - Parameters:
    ///   - design: The design.
    ///   - size: Picture size in pixels (the design's own shape when nil).
    /// - Returns: The PNG, or nil when drawing failed.
    static func pngData(for design: SlideDesign, size: CGSize? = nil) -> Data? {
        guard let png = image(for: design, size: size)?.pngData() else { return nil }
        return SlideDesignFile.embed(design, in: png)
    }
}
