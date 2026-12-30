//
//  SlideDesignerCanvas.swift
//  EclipseiPhone
//
//  The slide in the designer: tap something to pick it, drag to move it,
//  drag its corner or pinch to resize it. Moves snap to the slide's middle.
//  Thread Safety: Main thread only - SwiftUI view.
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import SwiftUI

// MARK: - SlideDesignerCanvas

/// The editable picture of the slide.
struct SlideDesignerCanvas: View {

    // MARK: - Constants

    private enum Metric {
        static let space = "SlideDesignerCanvas"
        /// The white corner square you see.
        static let handle: CGFloat = 14
        /// The area around the corner a finger can grab.
        static let handleReach: CGFloat = 44
        static let outline: CGFloat = 2
        static let snap = 0.015
        static let cornerRadius: CGFloat = 10
        static let dragStart: CGFloat = 3
        static let guideOpacity = 0.9
    }

    // MARK: - Properties

    @ObservedObject var model: SlideDesignerModel

    @State private var dragOrigin: SlideElement?
    @State private var snapsX = false
    @State private var snapsY = false

    // MARK: - Body

    var body: some View {
        let shape = SlideDesignRenderer.size(for: model.design)
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                if model.design.background == .clear { SlideCheckerboard() }
                SlideDesignView(design: model.design)
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { model.selectedID = nil }
                ForEach(model.design.elements) { element in
                    grip(for: element, in: geo.size)
                }
                guides(in: geo.size)
            }
            .coordinateSpace(name: Metric.space)
        }
        .aspectRatio(shape.width / shape.height, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: Metric.cornerRadius, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Slide")
    }

    // MARK: - Private Helpers

    private func grip(for element: SlideElement, in size: CGSize) -> some View {
        let frame = element.frame(in: size)
        let isSelected = element.id == model.selectedID
        return Rectangle()
            .fill(Color.clear)
            .contentShape(Rectangle())
            .overlay(Rectangle().strokeBorder(Color.accentColor.opacity(isSelected ? 1 : 0), lineWidth: Metric.outline))
            .overlay(alignment: .bottomTrailing) {
                if isSelected { resizeCorner(for: element, in: size) }
            }
            .frame(width: frame.width, height: frame.height)
            .offset(x: frame.minX, y: frame.minY)
            .onTapGesture { model.selectedID = element.id }
            .gesture(moveGesture(for: element, in: size))
            .simultaneousGesture(pinchGesture(for: element))
            .accessibilityElement()
            .accessibilityLabel(Self.name(of: element))
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { model.selectedID = element.id }
    }

    private func resizeCorner(for element: SlideElement, in size: CGSize) -> some View {
        Rectangle()
            .fill(Color.white)
            .overlay(Rectangle().strokeBorder(Color.accentColor, lineWidth: Metric.outline))
            .frame(width: Metric.handle, height: Metric.handle)
            .frame(width: Metric.handleReach, height: Metric.handleReach)
            .contentShape(Rectangle())
            .offset(x: Metric.handleReach / 2, y: Metric.handleReach / 2)
            .gesture(resizeGesture(for: element, in: size))
            .accessibilityLabel("Resize")
            .accessibilityHint("Drag to resize")
    }

    private func moveGesture(for element: SlideElement, in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: Metric.dragStart, coordinateSpace: .named(Metric.space))
            .onChanged { value in
                let origin = begin(element)
                guard !origin.coversSlide else { return }
                var x = origin.centerX + value.translation.width / size.width
                var y = origin.centerY + value.translation.height / size.height
                snapsX = abs(x - 0.5) < Metric.snap
                snapsY = abs(y - 0.5) < Metric.snap
                if snapsX { x = 0.5 }
                if snapsY { y = 0.5 }
                model.update(element.id) {
                    $0.centerX = x
                    $0.centerY = y
                }
            }
            .onEnded { _ in finish() }
    }

    private func resizeGesture(for element: SlideElement, in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: Metric.dragStart, coordinateSpace: .named(Metric.space))
            .onChanged { value in
                let origin = begin(element)
                var sized = origin
                sized.width = (origin.width + value.translation.width / size.width).clampedSide
                sized.height = (origin.height + value.translation.height / size.height).clampedSide
                if origin.isRound { sized.growRound(slideAspect: model.design.slideAspect) }
                sized.centerX = origin.centerX + (sized.width - origin.width) / 2
                sized.centerY = origin.centerY + (sized.height - origin.height) / 2
                model.update(element.id) { $0 = sized }
            }
            .onEnded { _ in finish() }
    }

    /// Two fingers on something grow or shrink it around its middle.
    private func pinchGesture(for element: SlideElement) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let origin = begin(element)
                guard !origin.coversSlide else { return }
                var sized = origin
                sized.width = (origin.width * value.magnification).clampedSide
                sized.height = (origin.height * value.magnification).clampedSide
                if origin.kind == .text {
                    let range = SlideElement.textSizeRange
                    sized.textSize = min(max(origin.textSize * value.magnification, range.lowerBound), range.upperBound)
                }
                model.update(element.id) { $0 = sized }
            }
            .onEnded { _ in finish() }
    }

    private func begin(_ element: SlideElement) -> SlideElement {
        if let dragOrigin, dragOrigin.id == element.id { return dragOrigin }
        model.checkpoint()
        model.selectedID = element.id
        dragOrigin = element
        return element
    }

    private func finish() {
        dragOrigin = nil
        snapsX = false
        snapsY = false
        model.endRun()
    }

    @ViewBuilder
    private func guides(in size: CGSize) -> some View {
        if snapsX {
            Rectangle()
                .fill(Color.accentColor.opacity(Metric.guideOpacity))
                .frame(width: 1, height: size.height)
                .offset(x: size.width / 2)
                .allowsHitTesting(false)
        }
        if snapsY {
            Rectangle()
                .fill(Color.accentColor.opacity(Metric.guideOpacity))
                .frame(width: size.width, height: 1)
                .offset(y: size.height / 2)
                .allowsHitTesting(false)
        }
    }

    /// What VoiceOver calls one thing on the slide.
    static func name(of element: SlideElement) -> String {
        switch element.kind {
        case .text: return element.text.isEmpty ? "Empty text box" : "Text: \(element.text)"
        case .picture: return "Picture"
        case .shape: return "\(element.shape.label) shape"
        }
    }
}

// MARK: - SlideCheckerboard

/// Grey squares that stand for "see-through" behind a slide with no background.
struct SlideCheckerboard: View {

    private static let square: CGFloat = 10

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(white: 0.22)))
            let columns = Int((size.width / Self.square).rounded(.up))
            let rows = Int((size.height / Self.square).rounded(.up))
            for row in 0..<rows {
                for column in 0..<columns where (row + column).isMultiple(of: 2) {
                    let rect = CGRect(x: CGFloat(column) * Self.square, y: CGFloat(row) * Self.square,
                                      width: Self.square, height: Self.square)
                    context.fill(Path(rect), with: .color(Color(white: 0.3)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Resize Limits

private extension SlideElement {
    /// Keeps a circle round while it is resized.
    mutating func growRound(slideAspect: Double) {
        let side = Swift.min(Swift.max(width * slideAspect, height), Swift.min(slideAspect, 1))
        width = side / slideAspect
        height = side
    }
}

private extension Double {
    var clampedSide: Double { Swift.min(Swift.max(self, SlideElement.minimumSide), 1) }
}
