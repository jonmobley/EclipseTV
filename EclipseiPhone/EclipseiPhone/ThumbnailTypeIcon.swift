//
//  ThumbnailTypeIcon.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// Content kind shown as a top-leading glyph on a library thumbnail.
enum ThumbnailTypeIcon: Equatable {
    case photo
    case video
    case slideshow
    case website
    case webVideo
    case pdf
    case camera
    case ptzCamera
    case livePoll
    case countdown
    case prompter
    case template
    /// A slide made in the slide designer (the + menu's Slide).
    case slide

    /// SF Symbol for this kind of content, everywhere it is named: the + menu, tile
    /// placeholders and the hero. Website, PDF, Prompter and Slideshow use the same
    /// symbols as the Mac app (`AddMediaList` / `MediaTypeVisual` in eclipsepro).
    var systemName: String {
        switch self {
        case .photo: return "photo.fill"
        case .video: return "play.fill"
        case .slideshow: return "photo.on.rectangle.angled"
        case .website: return "globe"
        case .webVideo: return "play.rectangle.fill"
        case .pdf: return "doc.text"
        case .camera: return "camera.fill"
        case .ptzCamera: return "web.camera"
        case .livePoll: return "chart.bar.fill"
        case .countdown: return "timer"
        case .prompter: return "text.viewfinder"
        case .template: return "textformat"
        case .slide: return "rectangle.and.pencil.and.ellipsis"
        }
    }

    /// VoiceOver fragment appended to the tile name.
    var spokenName: String {
        switch self {
        case .photo: return "photo"
        case .video: return "video"
        case .slideshow: return "slideshow"
        case .website: return "website"
        case .webVideo: return "video link"
        case .pdf: return "PDF"
        case .camera: return "camera"
        case .ptzCamera: return "PTZ camera"
        case .livePoll: return "Poll"
        case .countdown: return "countdown"
        case .prompter: return "prompter"
        case .template: return "template"
        case .slide: return "slide"
        }
    }

    /// Camera / Live Poll / Countdown keep the disc with no still so the tile reads.
    var showsWithoutThumbnail: Bool {
        self == .camera || self == .ptzCamera || self == .livePoll || self == .countdown
            || self == .prompter
    }

    /// Camera and Countdown fill the card centre themselves (preview / clock), so
    /// the large placeholder glyph is dropped. A poll card has nothing else there.
    var hidesCenterPlaceholder: Bool {
        self == .camera || self == .ptzCamera || self == .countdown
    }

    /// Photos already read as stills from the art; skip the overlay disc.
    var showsOnThumbnail: Bool {
        self != .photo
    }

    /// `play.fill` sits optically left of center in the disc.
    var usesPlayFill: Bool {
        self == .video
    }

    /// Photo vs video for a library still or clip.
    static func media(isVideo: Bool) -> ThumbnailTypeIcon {
        isVideo ? .video : .photo
    }
}

/// Dark disc + white glyph so the type reads on light or dark thumbnail art.
final class ThumbnailTypeIconView: UIView {

    /// Off since 2026-11-22: tiles carry no corner glyph, like the Mac app. The kind
    /// still reaches VoiceOver through `spokenName`, and videos keep their duration.
    static let showsOnTiles = false

    static let side: CGFloat = 24
    static let inset: CGFloat = 8
    /// Gap between the disc (or Rewind) and a left-aligned on-card title.
    static let titleSpacing: CGFloat = 6

    private let iconView = UIImageView()
    /// Last icon shown, or nil when hidden.
    private(set) var appliedIcon: ThumbnailTypeIcon?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isHidden = true
        isUserInteractionEnabled = false
        backgroundColor = UIColor.black.withAlphaComponent(0.55)
        layer.cornerRadius = Self.side / 2
        clipsToBounds = true

        iconView.tintColor = .white
        iconView.contentMode = .scaleAspectFit
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)
        NSLayoutConstraint.activate([
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 13),
            iconView.heightAnchor.constraint(equalToConstant: 13)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Shows `icon`, or hides when `icon` is nil.
    func apply(_ icon: ThumbnailTypeIcon?) {
        appliedIcon = icon
        isHidden = icon == nil
        guard let icon else { return }
        let config = UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        iconView.image = UIImage(systemName: icon.systemName, withConfiguration: config)
        // play.fill sits optically left of geometric center in a round disc.
        iconView.transform = icon.usesPlayFill
            ? CGAffineTransform(translationX: 1, y: 0)
            : .identity
        accessibilityLabel = icon.spokenName
    }
}
