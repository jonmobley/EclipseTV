//
//  LibraryCameraRoll.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// Camera Roll: the Library's photos and recordings that Eclipse's own camera took.
///
/// They stay in the Library with everything else (All, Image, Video); Camera Roll is
/// the filter that shows only them, newest first, and a small camera mark tells them
/// apart from imported media in the mixed lists.
enum LibraryCameraRoll {

    /// When each capture was taken, keyed by its Library id.
    ///
    /// Built once per reload: `CaptureStore.record(id:)` walks the whole capture list,
    /// which is too slow to ask per tile.
    @MainActor
    static func captureDates(from store: CaptureStore? = nil) -> [String: Date] {
        var dates: [String: Date] = [:]
        for record in (store ?? .shared).records where !record.isDeleted {
            dates[record.libraryFileName] = record.capturedAt
            dates[record.id] = record.capturedAt
        }
        return dates
    }

    /// The captures among `media`, newest first. Captures taken at the same instant
    /// keep the Library's own order.
    static func items(
        in media: [LibraryItemDTO],
        captureDates: [String: Date]
    ) -> [LibraryItemDTO] {
        media.enumerated()
            .compactMap { index, item -> (index: Int, item: LibraryItemDTO, date: Date)? in
                guard let date = captureDates[item.id] else { return nil }
                return (index, item, date)
            }
            .sorted { $0.date != $1.date ? $0.date > $1.date : $0.index < $1.index }
            .map(\.item)
    }
}

// MARK: - Tile mark

/// Small camera disc in a tile's top-leading corner: "taken with Eclipse's camera".
/// Dark, never blue: blue means "on the TV".
final class CameraRollMarkView: UIView {

    static let side: CGFloat = 24
    static let inset: CGFloat = 8

    private let glyph = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = UIColor.black.withAlphaComponent(0.6)
        layer.cornerRadius = Self.side / 2
        glyph.image = UIImage(
            systemName: ThumbnailTypeIcon.camera.systemName,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        )
        glyph.tintColor = .white
        glyph.contentMode = .center
        glyph.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glyph)
        NSLayoutConstraint.activate([
            glyph.centerXAnchor.constraint(equalTo: centerXAnchor),
            glyph.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

extension LibraryThumbnailCell {

    /// What VoiceOver adds to a Camera Roll tile's name.
    static let cameraRollSpokenNote = "Camera Roll"

    /// Shows or hides the Camera Roll mark. Call after `configure`, which hides it.
    func setCameraRollMark(_ shown: Bool) {
        // Never build the mark just to hide it.
        guard shown || cameraRollMark != nil else { return }
        let mark = cameraRollMark ?? installCameraRollMark()
        mark.isHidden = !shown
        guard shown else { return }
        cardView.bringSubviewToFront(mark)
        accessibilityLabel = [accessibilityLabel, Self.cameraRollSpokenNote]
            .compactMap { $0 }
            .joined(separator: ", ")
    }

    var isShowingCameraRollMark: Bool {
        cameraRollMark?.isHidden == false
    }

    private func installCameraRollMark() -> CameraRollMarkView {
        let mark = CameraRollMarkView()
        mark.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(mark)
        NSLayoutConstraint.activate([
            mark.leadingAnchor.constraint(
                equalTo: cardView.leadingAnchor, constant: CameraRollMarkView.inset
            ),
            mark.topAnchor.constraint(
                equalTo: cardView.topAnchor, constant: CameraRollMarkView.inset
            ),
            mark.widthAnchor.constraint(equalToConstant: CameraRollMarkView.side),
            mark.heightAnchor.constraint(equalToConstant: CameraRollMarkView.side)
        ])
        cameraRollMark = mark
        return mark
    }
}
