//
//  SlideDesignerModel+Background.swift
//  EclipseiPhone
//
//  Description: Background changes in the slide designer: blend, solid
//               colour or none, and the picture that covers the slide.
//  Thread Safety: Main thread only - part of the designer's model.
//

import Foundation

extension SlideDesignerModel {

    // MARK: - Public Interface

    /// Changes what is drawn behind the elements.
    /// - Parameter kind: Blend, solid colour or nothing.
    func setBackground(_ kind: SlideBackgroundKind) {
        guard kind != design.background else { return }
        checkpoint()
        design.backgroundKind = kind
    }

    /// Changes the solid background colour.
    /// - Parameter hex: The colour, as 0xRRGGBB.
    func setSolidColour(_ hex: UInt32) {
        guard hex != design.startHex || design.background != .solid else { return }
        checkpoint("solid")
        design.startHex = hex
        design.backgroundKind = .solid
    }

    /// Covers the slide with a picture behind everything else, in place of
    /// the background picture it already had.
    /// - Parameter data: The picture's file bytes.
    func setBackgroundPicture(_ data: Data) {
        var picture = SlideElement.picture(data)
        picture.coverSlide()
        if let index = design.backgroundPictureIndex {
            checkpoint()
            if selectedID == design.elements[index].id { selectedID = picture.id }
            design.elements[index] = picture
        } else if design.hasRoom {
            checkpoint()
            design.elements.insert(picture, at: 0)
        }
    }

    /// Takes the background picture off the slide.
    func removeBackgroundPicture() {
        guard let index = design.backgroundPictureIndex else { return }
        checkpoint()
        if selectedID == design.elements[index].id { selectedID = nil }
        design.elements.remove(at: index)
    }
}
