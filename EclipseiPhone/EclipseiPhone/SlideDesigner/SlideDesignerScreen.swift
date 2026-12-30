//
//  SlideDesignerScreen.swift
//  EclipseiPhone
//
//  The slide designer: the slide on top, Text / Picture / Shape buttons under
//  it, then the settings for whatever is picked. Cancel, Undo and Done sit in
//  the bar.
//  Thread Safety: Main thread only - SwiftUI view.
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import PhotosUI
import SwiftUI

// MARK: - SlideDesignerScreen

/// The whole designer, shown full screen.
struct SlideDesignerScreen: View {

    // MARK: - Constants

    private enum Metric {
        /// Most of the screen's height the slide may take, so settings stay in reach.
        static let slideShare: CGFloat = 0.42
        static let slidePadding: CGFloat = 16
    }

    // MARK: - Properties

    @StateObject var model: SlideDesignerModel
    /// "New Slide" or "Edit Slide".
    let title: String
    /// "Add" for a new slide, "Done" for an edit.
    let doneTitle: String
    let onDone: (SlideDesign) -> Void
    let onCancel: () -> Void

    @State private var pickedPhoto: PhotosPickerItem?
    @State private var asksToDiscard = false
    @State private var isNamingTemplate = false
    @State private var templateName = ""
    /// "Saved to Your Templates" or why it could not be saved.
    @State private var templateNotice: String?

    // MARK: - Body

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                VStack(spacing: 0) {
                    SlideDesignerCanvas(model: model)
                        .padding(Metric.slidePadding)
                        .frame(maxHeight: geo.size.height * Metric.slideShare)
                    addBar
                    Divider()
                    SlideDesignerPanel(model: model)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { bar }
            .confirmationDialog("Discard your changes?", isPresented: $asksToDiscard, titleVisibility: .visible) {
                Button("Discard Changes", role: .destructive, action: onCancel)
                Button("Keep Editing", role: .cancel) {}
            }
            .alert("Save as Template", isPresented: $isNamingTemplate) {
                TextField("Name", text: $templateName)
                Button("Cancel", role: .cancel) {}
                Button("Save", action: saveTemplate)
            } message: {
                Text("It shows under Your Templates when you add a slide.")
            }
            .alert(
                templateNotice ?? "",
                isPresented: Binding(get: { templateNotice != nil }, set: { if !$0 { templateNotice = nil } })
            ) {
                Button("OK", role: .cancel) {}
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: pickedPhoto) { _, item in
            guard let item else { return }
            pickedPhoto = nil
            Task {
                guard let data = await SlidePhotoLoader.storedData(from: item) else { return }
                model.add(.picture(data))
            }
        }
    }

    // MARK: - Private Helpers

    @ToolbarContentBuilder
    private var bar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") {
                if model.canUndo { asksToDiscard = true } else { onCancel() }
            }
        }
        ToolbarItem(placement: .primaryAction) {
            Button {
                model.undo()
            } label: {
                Label("Undo", systemImage: "arrow.uturn.backward")
            }
            .disabled(!model.canUndo)
        }
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button("Save as Template…", systemImage: "square.and.arrow.down.on.square") {
                    templateName = model.design.cardName
                    isNamingTemplate = true
                }
            } label: {
                Label("More", systemImage: "ellipsis.circle")
            }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button(doneTitle) { onDone(model.design) }
                .fontWeight(.semibold)
        }
    }

    private func saveTemplate() {
        let saved = SlideTemplateStore.shared.save(model.design, named: templateName)
        templateNotice = saved == nil ? "The template could not be saved." : "Saved to Your Templates"
    }

    private var addBar: some View {
        HStack(spacing: 10) {
            Button {
                model.add(.text("Text"))
            } label: {
                Label("Text", systemImage: "textformat")
            }
            PhotosPicker(selection: $pickedPhoto, matching: .images) {
                Label("Picture", systemImage: "photo")
            }
            Button {
                model.add(.shape())
            } label: {
                Label("Shape", systemImage: "square.on.circle")
            }
        }
        .buttonStyle(.bordered)
        .disabled(!model.design.hasRoom)
        .padding(.horizontal, Metric.slidePadding)
        .padding(.bottom, 12)
    }
}
