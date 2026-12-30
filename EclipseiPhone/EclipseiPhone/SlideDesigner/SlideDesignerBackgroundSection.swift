//
//  SlideDesignerBackgroundSection.swift
//  EclipseiPhone
//
//  The designer's Background choices: a colour blend, one solid colour, or
//  none (see-through), plus a picture laid over the whole slide.
//  Thread Safety: Main thread only - SwiftUI view.
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import PhotosUI
import SwiftUI

// MARK: - SlideDesignerBackgroundSection

/// Background settings shown while nothing on the slide is picked.
struct SlideDesignerBackgroundSection: View {

    // MARK: - Constants

    private static let swatchSize: CGFloat = 34
    private static let swatchRingGap: CGFloat = 4

    // MARK: - Properties

    @ObservedObject var model: SlideDesignerModel
    @State private var pickedPhoto: PhotosPickerItem?

    // MARK: - Body

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("Background", selection: Binding(
                get: { model.design.background },
                set: { model.setBackground($0) }
            )) {
                ForEach(SlideBackgroundKind.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            switch model.design.background {
            case .blend: blends
            case .solid: solid
            case .clear: clearNote
            }
            pictureRow
        }
        .onChange(of: pickedPhoto) { _, item in
            guard let item else { return }
            pickedPhoto = nil
            Task {
                guard let data = await SlidePhotoLoader.storedData(from: item) else { return }
                model.setBackgroundPicture(data)
            }
        }
    }

    // MARK: - Private Helpers

    private var blends: some View {
        VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: Self.swatchSize + Self.swatchRingGap * 2), spacing: 8)],
                      alignment: .leading, spacing: 8) {
                ForEach(TitleSlideBlend.all) { blend in
                    swatch(blend)
                }
            }
            HStack(spacing: 16) {
                ColorPicker("First colour", selection: ownColour(isStart: true), supportsOpacity: false)
                ColorPicker("Second colour", selection: ownColour(isStart: false), supportsOpacity: false)
            }
            .font(.subheadline)
        }
    }

    private var solid: some View {
        ColorPicker("Colour", selection: Binding(
            get: { TitleSlideBlend.color(model.design.startHex) },
            set: { if let hex = TitleSlideBlend.hex(of: $0) { model.setSolidColour(hex) } }
        ), supportsOpacity: false)
    }

    private var clearNote: some View {
        Text("No background. The slide is see-through around what you put on it.")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var pictureRow: some View {
        let title = model.design.backgroundPictureIndex == nil ? "Background Picture…" : "Change Picture…"
        return HStack(spacing: 12) {
            PhotosPicker(selection: $pickedPhoto, matching: .images) {
                Label(title, systemImage: "photo")
            }
            .buttonStyle(.bordered)
            if model.design.backgroundPictureIndex != nil {
                Button("Remove", role: .destructive) { model.removeBackgroundPicture() }
                    .buttonStyle(.bordered)
            }
        }
    }

    /// One of the blend's two colours as something a colour picker can change.
    private func ownColour(isStart: Bool) -> Binding<Color> {
        Binding(
            get: { TitleSlideBlend.color(isStart ? model.design.startHex : model.design.endHex) },
            set: { colour in
                guard let hex = TitleSlideBlend.hex(of: colour) else { return }
                model.setBlend(.own(startHex: isStart ? hex : model.design.startHex,
                                    endHex: isStart ? model.design.endHex : hex))
            }
        )
    }

    private func swatch(_ blend: TitleSlideBlend) -> some View {
        let isChosen = blend.startHex == model.design.startHex && blend.endHex == model.design.endHex
        return Button {
            model.setBlend(blend)
        } label: {
            Circle()
                .fill(LinearGradient(colors: [blend.glow, blend.end], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: Self.swatchSize, height: Self.swatchSize)
                .padding(Self.swatchRingGap)
                .overlay(Circle().strokeBorder(Color.accentColor.opacity(isChosen ? 1 : 0), lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(blend.name)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

// MARK: - SlidePhotoLoader

/// Turns a photo picked from the library into bytes a design can keep.
enum SlidePhotoLoader {

    /// - Parameter item: The picked photo.
    /// - Returns: PNG bytes sized for a slide, or nil when it could not be read.
    static func storedData(from item: PhotosPickerItem) async -> Data? {
        guard let raw = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: raw) else { return nil }
        return await MainActor.run { SlideDesign.storedData(for: image) }
    }
}
