//
//  SlideDesign.swift
//  EclipseiPhone
//
//  Description: What a designed slide holds: its two background colours and
//               a stack of elements (text boxes, pictures, shapes), each
//               placed as a fraction of the slide so it draws at any size.
//  Thread Safety: Value types - safe from any thread.
//

import Foundation

// MARK: - SlideElementKind

/// What one element on a slide is.
enum SlideElementKind: String, Codable {
    case text
    case picture
    case shape
}

// MARK: - SlideShape

/// The outline of a shape element.
enum SlideShape: String, Codable, CaseIterable, Identifiable {
    case rectangle
    case rounded
    /// Always round, whatever the slide's shape.
    case circle
    /// Stretches to its box.
    case oval

    var id: String { rawValue }

    /// Name people see.
    var label: String {
        switch self {
        case .rectangle: return "Rectangle"
        case .rounded: return "Rounded"
        case .circle: return "Circle"
        case .oval: return "Oval"
        }
    }
}

// MARK: - SlideBackgroundKind

/// What is drawn behind a slide's elements.
enum SlideBackgroundKind: String, Codable, CaseIterable, Identifiable {
    /// Two colours blended corner to corner, with a soft glow.
    case blend
    /// One flat colour (the design's first colour).
    case solid
    /// Nothing: the slide is see-through around its elements.
    case clear = "none"

    var id: String { rawValue }

    /// Name people see.
    var label: String {
        switch self {
        case .blend: return "Blend"
        case .solid: return "Solid"
        case .clear: return "None"
        }
    }
}

// MARK: - SlideTextAlignment

/// How the lines of a text box line up.
enum SlideTextAlignment: String, Codable, CaseIterable, Identifiable {
    case leading
    case center
    case trailing

    var id: String { rawValue }

    /// Name people see.
    var label: String {
        switch self {
        case .leading: return "Left"
        case .center: return "Centre"
        case .trailing: return "Right"
        }
    }

    /// Symbol for the alignment picker.
    var symbol: String {
        switch self {
        case .leading: return "text.alignleft"
        case .center: return "text.aligncenter"
        case .trailing: return "text.alignright"
        }
    }
}

// MARK: - SlideElement

/// One thing on a slide. Position and size are fractions of the slide
/// (0...1), measured to the element's centre.
///
/// Thread Safety: Value type.
struct SlideElement: Codable, Equatable, Identifiable {

    // MARK: - Constants

    /// Smallest width or height an element can be dragged to.
    static let minimumSide = 0.04
    /// Text size range, as a fraction of the slide's height.
    static let textSizeRange = 0.02...0.4

    // MARK: - Properties

    var id = UUID()
    var kind: SlideElementKind
    var centerX = 0.5
    var centerY = 0.5
    var width = 0.5
    var height = 0.2
    /// Text colour, or a shape's fill, as 0xRRGGBB.
    var colorHex: UInt32 = 0xFFFFFF
    /// 0 (clear) to 1 (solid).
    var opacity = 1.0
    /// Words of a text box.
    var text = ""
    /// Letter height as a fraction of the slide's height.
    var textSize = 0.1
    var isBold = true
    var alignment = SlideTextAlignment.center
    var shape = SlideShape.rounded
    /// The picture's file bytes (PNG or JPEG).
    var pictureData: Data?
    /// Whether a picture is cropped to fill its box rather than fitted in it.
    var pictureFills = false

    // MARK: - Factories

    /// A text box in the middle of the slide.
    static func text(_ words: String, size: Double = 0.1, bold: Bool = true) -> SlideElement {
        var element = SlideElement(kind: .text)
        element.text = words
        element.textSize = size
        element.isBold = bold
        element.width = 0.84
        element.height = size * 1.6
        return element
    }

    /// A picture fitted in a box in the middle of the slide.
    static func picture(_ data: Data) -> SlideElement {
        var element = SlideElement(kind: .picture)
        element.pictureData = data
        element.width = 0.4
        element.height = 0.4
        return element
    }

    /// A see-through rounded panel in the middle of the slide.
    static func shape(_ shape: SlideShape = .rounded) -> SlideElement {
        var element = SlideElement(kind: .shape)
        element.shape = shape
        element.colorHex = 0x000000
        element.opacity = 0.35
        element.width = 0.6
        element.height = 0.3
        return element
    }

    // MARK: - Geometry

    /// The element's box inside a slide of the given size.
    func frame(in size: CGSize) -> CGRect {
        CGRect(
            x: (centerX - width / 2) * size.width,
            y: (centerY - height / 2) * size.height,
            width: width * size.width,
            height: height * size.height
        )
    }

    /// Whether this element is a circle, which keeps a square box.
    var isRound: Bool { kind == .shape && shape == .circle }

    /// Makes the box square on screen, as large as fits inside the box it had.
    /// - Parameter slideAspect: The slide's width divided by its height.
    mutating func makeSquare(slideAspect: Double) {
        guard slideAspect > 0 else { return }
        let side = min(width * slideAspect, height)
        width = side / slideAspect
        height = side
    }

    /// Whether this element covers the whole slide (a background picture).
    var coversSlide: Bool {
        width >= 1 && height >= 1 && abs(centerX - 0.5) < 0.001 && abs(centerY - 0.5) < 0.001
    }

    /// Stretches the element over the whole slide.
    mutating func coverSlide() {
        centerX = 0.5
        centerY = 0.5
        width = 1
        height = 1
        pictureFills = true
    }

    /// Keeps the centre on the slide and the size within sensible limits.
    mutating func clamp() {
        width = min(max(width, Self.minimumSide), 1)
        height = min(max(height, Self.minimumSide), 1)
        centerX = min(max(centerX, 0), 1)
        centerY = min(max(centerY, 0), 1)
        opacity = min(max(opacity, 0), 1)
        textSize = min(max(textSize, Self.textSizeRange.lowerBound), Self.textSizeRange.upperBound)
    }
}

// MARK: - SlideDesign

/// A whole slide: background colours and its elements, back to front.
///
/// Thread Safety: Value type.
struct SlideDesign: Codable, Equatable {

    // MARK: - Constants

    /// Format number written with every design.
    static let currentVersion = 1
    /// Card name used when a slide has no words.
    static let fallbackName = "Slide"
    /// Longest card name taken from a slide's words.
    static let maximumNameLength = 80
    /// Most elements one slide may hold.
    static let maximumElements = 40

    // MARK: - Properties

    var version = SlideDesign.currentVersion
    /// Background colour at the top left, as 0xRRGGBB.
    var startHex: UInt32
    /// Background colour at the bottom right, as 0xRRGGBB.
    var endHex: UInt32
    /// Colour of the soft glow near the top right, as 0xRRGGBB.
    var glowHex: UInt32
    /// Whether the slide was made for a vertical show.
    var isVertical = false
    /// What is drawn behind the elements; nil (older slides) means a blend.
    var backgroundKind: SlideBackgroundKind?
    /// Elements, the first one at the back.
    var elements: [SlideElement] = []

    // MARK: - Derived

    /// What is drawn behind the elements.
    var background: SlideBackgroundKind { backgroundKind ?? .blend }

    /// The slide's width divided by its height.
    var slideAspect: Double { isVertical ? 9.0 / 16.0 : 16.0 / 9.0 }

    /// Where the background picture sits in the stack, when the slide has one.
    var backgroundPictureIndex: Int? {
        guard let first = elements.first, first.kind == .picture, first.coversSlide else { return nil }
        return 0
    }

    /// Whether another element may be added.
    var hasRoom: Bool { elements.count < Self.maximumElements }

    /// Name of the card this slide becomes: its first words, made safe as a
    /// file name.
    var cardName: String {
        let words = elements.first { $0.kind == .text && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }?.text ?? ""
        let safe = words
            .components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>\n\r\t"))
            .joined(separator: " ")
            .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ".")))
        return safe.isEmpty ? Self.fallbackName : String(safe.prefix(Self.maximumNameLength))
    }

    // MARK: - Editing

    /// Position of an element in the stack, or nil when it is not on the slide.
    func index(of id: UUID?) -> Int? {
        guard let id else { return nil }
        return elements.firstIndex { $0.id == id }
    }

    /// Moves an element one step towards the front (+1) or the back (-1).
    mutating func shift(_ id: UUID, by step: Int) {
        guard let from = index(of: id) else { return }
        let to = min(max(from + step, 0), elements.count - 1)
        guard to != from else { return }
        elements.swapAt(from, to)
    }
}
