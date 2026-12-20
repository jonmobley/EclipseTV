//
//  TemplateArtViews.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//
//  Description: How a Templates frame or background is drawn in the grid, and
//               the page that previews one and adds it.
//  Thread Safety: Main thread only - SwiftUI views.
//

import SwiftUI

// MARK: - TemplateArtPreview

/// A frame or background in a screen shape. A frame is see-through, so it is
/// drawn over a stand-in camera picture.
struct TemplateArtPreview: View {

    let item: TemplateArtItem
    let orientation: ExternalOutputOrientation
    var cornerRadius: CGFloat = 12

    var body: some View {
        ZStack {
            if item.kind == .frame {
                cameraStandIn
            } else {
                Color(white: 0.08)
            }
            if let image = TemplateArtLibrary.thumbnail(for: item, orientation: orientation) {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            }
        }
        .aspectRatio(orientation.aspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color(.separator), lineWidth: 1)
        )
        .accessibilityHidden(true)
    }

    /// A plain grey scene with a figure, so the clear middle reads as "you are here".
    private var cameraStandIn: some View {
        GeometryReader { proxy in
            ZStack {
                LinearGradient(
                    colors: [Color(white: 0.34), Color(white: 0.2)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                Image(systemName: "person.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(Color(white: 0.5))
                    .frame(height: min(proxy.size.width, proxy.size.height) * 0.5)
            }
        }
    }
}

// MARK: - TemplateArtDetailView

/// Preview of one frame or background with its Add button.
struct TemplateArtDetailView: View {

    let item: TemplateArtItem
    let themeName: String

    @State private var isAdded = false
    @State private var didUseBackground = false
    @State private var confirmsBackground = false
    @State private var failure: TemplateArtAdder.AddError?

    private var orientation: ExternalOutputOrientation { ExternalOutputSettings.orientation }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                TemplateArtPreview(item: item, orientation: orientation)
                    .frame(maxHeight: 420)
                VStack(spacing: 4) {
                    Text(item.name)
                        .font(.title2.weight(.bold))
                    Text("\(themeName) · \(item.kind == .frame ? "Camera Frame" : "Background")")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                actionButton
                Text(footnote)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(20)
        }
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            isAdded = item.kind == .frame && TemplateArtAdder.shared.isFrameAdded(item)
        }
        .confirmationDialog(
            "Replace the Background?",
            isPresented: $confirmsBackground,
            titleVisibility: .visible
        ) {
            Button("Use as Background") { useAsBackground() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This replaces your current Background picture. If the Background is on the TV now, the TV changes too.")
        }
        .alert(
            failure?.alert.title ?? "",
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(failure?.alert.message ?? "")
        }
    }

    @ViewBuilder
    private var actionButton: some View {
        if item.kind == .frame {
            Button {
                addFrame()
            } label: {
                Label(
                    isAdded ? "Added to Camera Frames" : "Add to Camera Frames",
                    systemImage: isAdded ? "checkmark" : "plus"
                )
                .frame(maxWidth: .infinity, minHeight: 30)
            }
            .buttonStyle(.borderedProminent)
            .disabled(isAdded)
        } else {
            Button {
                confirmsBackground = true
            } label: {
                Label(
                    didUseBackground ? "Now Your Background" : "Use as Background",
                    systemImage: didUseBackground ? "checkmark" : "photo"
                )
                .frame(maxWidth: .infinity, minHeight: 30)
            }
            .buttonStyle(.borderedProminent)
            .disabled(didUseBackground)
        }
    }

    private var footnote: String {
        if item.kind == .frame {
            return isAdded
                ? "It is in your camera's frames for Landscape and Vertical. Switch it on from the camera."
                : "Adds this frame for both Landscape and Vertical. Nothing changes on the TV until you switch it on in the camera."
        }
        return didUseBackground
            ? "This is now your Background."
            : "Replaces your current Background picture."
    }

    private func addFrame() {
        switch TemplateArtAdder.shared.addFrame(item) {
        case .success: isAdded = true
        case .failure(let error): failure = error
        }
    }

    private func useAsBackground() {
        switch TemplateArtAdder.shared.useAsBackground(item) {
        case .success: didUseBackground = true
        case .failure(let error): failure = error
        }
    }
}
