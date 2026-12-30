//
//  SlideTemplatePickerView.swift
//  EclipseiPhone
//
//  What + ▸ Slide shows once a person has saved templates: Start Blank first,
//  then Your Templates. Touch and hold a template to delete it.
//  Thread Safety: Main thread only - SwiftUI view.
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import SwiftUI

// MARK: - SlideTemplatePickerView

/// Chooser for a new slide's starting point.
struct SlideTemplatePickerView: View {

    // MARK: - Constants

    private enum Metric {
        static let spacing: CGFloat = 16
        static let cornerRadius: CGFloat = 12
        static let columns = [GridItem(.adaptive(minimum: 150, maximum: 260), spacing: spacing)]
        static let borderOpacity = 0.15
    }

    // MARK: - Properties

    @ObservedObject var templates: SlideTemplateStore
    /// Whether the Show is Vertical, so tiles are drawn in its shape.
    let isVertical: Bool
    /// A template's design, or nil for Start Blank.
    let onChoose: (SlideDesign?) -> Void
    let onCancel: () -> Void

    @State private var deleting: SavedSlideTemplate?

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    LazyVGrid(columns: Metric.columns, alignment: .leading, spacing: Metric.spacing) {
                        blankTile
                    }
                    if !templates.templates.isEmpty {
                        Text("Your Templates").font(.headline)
                        LazyVGrid(columns: Metric.columns, alignment: .leading, spacing: Metric.spacing) {
                            ForEach(templates.templates) { template in
                                tile(for: template)
                            }
                        }
                        Text("Touch and hold a template to delete it.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(20)
            }
            .navigationTitle("New Slide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
            }
            .alert(
                "Delete \u{201C}\(deleting?.name ?? "")\u{201D}?",
                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })
            ) {
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive) {
                    if let deleting { templates.delete(deleting.id) }
                }
            } message: {
                Text("Slides already made from it stay in your shows.")
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Private Helpers

    private var aspect: CGFloat { isVertical ? 9.0 / 16.0 : 16.0 / 9.0 }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Metric.cornerRadius, style: .continuous)
    }

    private var blankTile: some View {
        Button {
            onChoose(nil)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                shape
                    .fill(Color(.secondarySystemBackground))
                    .aspectRatio(aspect, contentMode: .fit)
                    .overlay {
                        Image(systemName: "plus")
                            .font(.title.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                    .overlay(shape.strokeBorder(Color.primary.opacity(Metric.borderOpacity), lineWidth: 1))
                Text("Start Blank").font(.subheadline.weight(.medium))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Start Blank")
    }

    private func tile(for template: SavedSlideTemplate) -> some View {
        var design = template.design
        design.isVertical = isVertical
        return Button {
            onChoose(design)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                SlideDesignView(design: design)
                    .aspectRatio(aspect, contentMode: .fit)
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(Color.primary.opacity(Metric.borderOpacity), lineWidth: 1))
                Text(template.name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Delete Template", systemImage: "trash", role: .destructive) { deleting = template }
        }
        .accessibilityLabel("\(template.name) template")
        .accessibilityAction(named: "Delete template") { deleting = template }
    }
}
