//
//  TemplatePickerView.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//
//  Description: The Templates sheet. Kind chips (Text Cards, Camera Frames,
//               Backgrounds) over a grid. Text cards keep the Mac's category
//               chips and open the field editor; frames and backgrounds are
//               listed by theme and open a preview with an Add button.
//  Thread Safety: Main thread only - SwiftUI view.
//

import SwiftUI

// MARK: - TemplatePickerView

/// Templates: ready-made text cards, camera frames and backgrounds.
///
/// A shelf, never a switcher: choosing something adds it to the user's own
/// things and puts nothing on the TV.
struct TemplatePickerView: View {

    // MARK: - Properties

    /// The open Show that receives a new text card; nil hides Text Cards
    /// (opened from the camera, where there may be no Show).
    let showId: UUID?
    /// The kind shown first.
    var initialKind: TemplateKind = .textCard
    var catalog: TemplateCatalog = .builtIn
    /// Called with the new card's id after Add.
    let onAdded: (UUID) -> Void
    let onCancel: () -> Void

    /// Nil = All.
    @State private var kind: TemplateKind?
    @State private var didApplyInitialKind = false
    @State private var category: OverlayCardCategory?
    /// Theme filter for frames and backgrounds; nil = every theme.
    @State private var themeId: String?
    @State private var chosen: OverlayCardTemplateKind?
    @State private var chosenArt: TemplateArtItem?
    /// Bumped when something is added, so the "Added" marks redraw.
    @State private var addedTick = 0

    private let columns = [GridItem(.adaptive(minimum: 150, maximum: 240), spacing: 12)]

    private var kinds: [TemplateKind] {
        (showId == nil ? [] : [.textCard]) + catalog.artKinds
    }

    private var filtered: [OverlayCardTemplate] {
        OverlayCardTemplate.gallery.filter { category == nil || $0.category == category }
    }

    private var categories: [OverlayCardCategory] {
        OverlayCardCategory.allCases.filter { kind in
            OverlayCardTemplate.gallery.contains { $0.category == kind }
        }
    }

    private var showsTextCards: Bool {
        showId != nil && (kind == nil || kind == .textCard)
    }

    /// Themes with the art that passes the kind filter, empty themes left out.
    private var artSections: [(theme: TemplateTheme, items: [TemplateArtItem])] {
        guard kind != .textCard else { return [] }
        return catalog.themes.compactMap { theme in
            guard kind == nil || themeId == nil || theme.id == themeId else { return nil }
            let items = theme.items.filter { kind == nil || $0.kind == kind }
            return items.isEmpty ? nil : (theme, items)
        }
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if kinds.count > 1 {
                        kindChips
                    }
                    if kind == .textCard {
                        categoryChips
                    } else if kind != nil, themesOfKind.count > 1 {
                        themeChips
                    }
                    ForEach(artSections, id: \.theme.id) { section in
                        sectionHeader(section.theme.name)
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(section.items) { item in
                                artTile(item)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    if showsTextCards {
                        if kind == nil {
                            sectionHeader(TemplateKind.textCard.label)
                        }
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(filtered) { template in
                                tile(template)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.vertical, 8)
            }
            .navigationTitle("Templates")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(item: $chosen) { kind in
                if let showId {
                    TemplateEditorView(
                        draft: TemplateCardDraft(newCardOf: kind),
                        isNew: true,
                        onCommit: { draft in
                            let card = TemplateCardStore.shared.create(
                                config: draft.config, name: draft.name, showId: showId
                            )
                            onAdded(card.id)
                        },
                        onCancel: { chosen = nil }
                    )
                }
            }
            .navigationDestination(item: $chosenArt) { item in
                TemplateArtDetailView(item: item, themeName: themeName(for: item))
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(showId == nil || addedTick > 0 ? "Done" : "Cancel", action: onCancel)
                }
            }
            .onAppear {
                guard !didApplyInitialKind else { return }
                didApplyInitialKind = true
                kind = kinds.contains(initialKind) ? initialKind : kinds.first
            }
            .onReceive(
                NotificationCenter.default.publisher(for: TemplateArtAdder.didChangeNotification)
            ) { _ in addedTick += 1 }
            .onReceive(
                NotificationCenter.default.publisher(for: CameraFrameStore.didChangeNotification)
            ) { _ in addedTick += 1 }
        }
    }

    private func themeName(for item: TemplateArtItem) -> String {
        catalog.themes.first { $0.items.contains(item) }?.name ?? ""
    }

    // MARK: - Subviews

    private var kindChips: some View {
        chipRow {
            chip("All", isOn: kind == nil) { kind = nil }
            ForEach(kinds) { option in
                chip(option.label, isOn: kind == option) {
                    kind = option
                    themeId = nil
                }
            }
        }
    }

    /// Themes that have something of the chosen kind.
    private var themesOfKind: [TemplateTheme] {
        guard let kind else { return [] }
        return catalog.themes.filter { !$0.items(of: kind).isEmpty }
    }

    private var themeChips: some View {
        chipRow {
            chip("All", isOn: themeId == nil) { themeId = nil }
            ForEach(themesOfKind) { theme in
                chip(theme.name, isOn: themeId == theme.id) { themeId = theme.id }
            }
        }
    }

    private var categoryChips: some View {
        chipRow {
            chip("All", isOn: category == nil) { category = nil }
            ForEach(categories) { kind in
                chip(kind.label, isOn: category == kind) { category = kind }
            }
        }
    }

    private func chipRow<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8, content: content)
                .padding(.horizontal, 16)
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.title3.weight(.bold))
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .accessibilityAddTraits(.isHeader)
    }

    private func chip(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(minHeight: 44)
                .foregroundStyle(isOn ? Color.white : Color.primary)
                .background(
                    Capsule().fill(isOn ? Color.accentColor : Color(.secondarySystemFill))
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func tile(_ template: OverlayCardTemplate) -> some View {
        Button {
            chosen = template.kind
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                TemplateThumbnailImage(config: template.sampleConfig)
                Text(template.displayName)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(template.displayName)
    }

    private func artTile(_ item: TemplateArtItem) -> some View {
        let isAdded = item.kind == .frame && TemplateArtAdder.shared.isFrameAdded(item)
        return Button {
            chosenArt = item
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                TemplateArtPreview(
                    item: item,
                    orientation: ExternalOutputSettings.orientation,
                    cornerRadius: 10
                )
                    .overlay(alignment: .topTrailing) {
                        if isAdded {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.title3)
                                .foregroundStyle(.white, .green)
                                .padding(6)
                        }
                    }
                Text(item.name)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .id("\(item.id)-\(addedTick)")
        .accessibilityLabel("\(item.name), \(item.kind == .frame ? "camera frame" : "background")")
        .accessibilityValue(isAdded ? "Added" : "")
    }
}

// MARK: - TemplateThumbnailImage

/// A 16:9 preview of a card as it sits on output.
struct TemplateThumbnailImage: View {

    let config: OverlayCardConfig

    var body: some View {
        Group {
            if let image = OverlayCardThumbnail.image(for: config) {
                Image(uiImage: image).resizable()
            } else {
                Color(white: 0.08)
            }
        }
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityHidden(true)
    }
}
