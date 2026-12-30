//
//  SlideDesignerPanel.swift
//  EclipseiPhone
//
//  The designer's settings under the slide: the picked text box, picture or
//  shape and its order, or the Background when nothing is picked.
//  Thread Safety: Main thread only - SwiftUI view.
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import PhotosUI
import SwiftUI

// MARK: - SlideDesignerPanel

/// Settings for whatever is picked on the slide.
struct SlideDesignerPanel: View {

    // MARK: - Constants

    private static let textLines = 1...4

    // MARK: - Properties

    @ObservedObject var model: SlideDesignerModel
    @State private var pickedPhoto: PhotosPickerItem?
    @FocusState private var isTyping: Bool

    // MARK: - Body

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let element = model.selected {
                    section(Self.title(for: element)) { settings(for: element) }
                    section("Arrange") { arrange(element) }
                } else {
                    section("Background") { SlideDesignerBackgroundSection(model: model) }
                    Text(model.design.elements.isEmpty
                         ? "Add a text box, picture or shape with the buttons above."
                         : "Tap something on the slide to change it.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: pickedPhoto) { _, item in
            guard let item, let id = model.selectedID else { return }
            pickedPhoto = nil
            Task {
                guard let data = await SlidePhotoLoader.storedData(from: item) else { return }
                model.checkpoint()
                model.update(id) { $0.pictureData = data }
            }
        }
        .onChange(of: model.selectedID) { _, _ in isTyping = false }
    }

    // MARK: - Element Settings

    @ViewBuilder
    private func settings(for element: SlideElement) -> some View {
        switch element.kind {
        case .text:
            textSettings
        case .picture:
            pictureSettings
        case .shape:
            Picker("Shape", selection: model.binding(\.shape, fallback: .rounded)) {
                ForEach(SlideShape.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            colourRow("Colour")
        }
        slider("See-through", value: model.binding(\.opacity, fallback: 1), range: 0.05...1, flipped: true)
    }

    @ViewBuilder
    private var textSettings: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            TextField("Words", text: model.binding(\.text, fallback: ""), axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(Self.textLines)
                .focused($isTyping)
            // Return adds a line, so the keyboard needs its own way out.
            if isTyping {
                Button("Done") { isTyping = false }
                    .fontWeight(.semibold)
            }
        }
        slider("Size", value: model.binding(\.textSize, fallback: 0.1), range: SlideElement.textSizeRange)
        HStack {
            Toggle("Bold", isOn: model.binding(\.isBold, fallback: true))
                .fixedSize()
            Spacer()
            Picker("Alignment", selection: model.binding(\.alignment, fallback: .center)) {
                ForEach(SlideTextAlignment.allCases) { place in
                    Image(systemName: place.symbol).accessibilityLabel(place.label).tag(place)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        }
        colourRow("Colour")
    }

    @ViewBuilder
    private var pictureSettings: some View {
        PhotosPicker(selection: $pickedPhoto, matching: .images) {
            Label("Change Picture…", systemImage: "photo")
        }
        .buttonStyle(.bordered)
        Toggle("Crop to fill its box", isOn: model.binding(\.pictureFills, fallback: false))
        Button("Use as Background") { model.useSelectedAsBackground() }
            .buttonStyle(.bordered)
            .accessibilityHint("Stretches this picture over the whole slide, behind everything else")
    }

    private func colourRow(_ label: String) -> some View {
        let hex = model.binding(\.colorHex, fallback: 0xFFFFFF)
        return ColorPicker(label, selection: Binding(
            get: { TitleSlideBlend.color(hex.wrappedValue) },
            set: { if let value = TitleSlideBlend.hex(of: $0) { hex.wrappedValue = value } }
        ), supportsOpacity: false)
    }

    private func slider(_ label: String, value: Binding<Double>, range: ClosedRange<Double>, flipped: Bool = false) -> some View {
        let shown = flipped
            ? Binding(get: { range.upperBound + range.lowerBound - value.wrappedValue },
                      set: { value.wrappedValue = range.upperBound + range.lowerBound - $0 })
            : value
        return VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.footnote)
                .foregroundStyle(.secondary)
            Slider(value: shown, in: range) { editing in
                if !editing { model.endRun() }
            }
            .accessibilityLabel(label)
        }
    }

    // MARK: - Arrange

    private func arrange(_ element: SlideElement) -> some View {
        let place = model.design.index(of: element.id)
        return HStack(spacing: 10) {
            arrangeButton("Forward", "square.2.stack.3d.top.filled") { model.shiftSelected(by: 1) }
                .disabled(place == model.design.elements.count - 1)
            arrangeButton("Backward", "square.2.stack.3d.bottom.filled") { model.shiftSelected(by: -1) }
                .disabled(place == 0)
            arrangeButton("Duplicate", "plus.square.on.square") { model.duplicateSelected() }
                .disabled(!model.design.hasRoom)
            arrangeButton("Delete", "trash", role: .destructive) { model.deleteSelected() }
        }
    }

    private func arrangeButton(
        _ title: String, _ symbol: String, role: ButtonRole? = nil, action: @escaping () -> Void
    ) -> some View {
        Button(role: role, action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                Text(title).font(.caption2)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered)
    }

    // MARK: - Private Helpers

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            content()
        }
    }

    private static func title(for element: SlideElement) -> String {
        switch element.kind {
        case .text: return "Text"
        case .picture: return "Picture"
        case .shape: return "Shape"
        }
    }
}
