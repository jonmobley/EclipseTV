//
//  WelcomeArtView.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// Which picture a welcome screen draws.
enum WelcomeArt: Equatable {
    /// A Show: a fanned stack of cards with photos, videos, websites, polls.
    case show
    /// A phone sending its blue (live) card to a TV.
    case tv
    /// A phone playing the Show on its own, no TV needed.
    case practice
}

/// Small drawn scenes for the welcome, built from plain views so they follow
/// light / dark mode and need no image files. Fixed 300×236 canvas.
final class WelcomeArtView: UIView {

    static let canvas = CGSize(width: 300, height: 236)

    private let art: WelcomeArt
    private let tint: UIColor
    /// Pieces that drop in, in order, when the screen arrives.
    private var pieces: [UIView] = []
    private let glow = CAGradientLayer()

    init(art: WelcomeArt, tint: UIColor) {
        self.art = art
        self.tint = tint
        super.init(frame: CGRect(origin: .zero, size: Self.canvas))
        isAccessibilityElement = false
        glow.type = .radial
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        layer.addSublayer(glow)
        switch art {
        case .show: drawShow()
        case .tv: drawTV()
        case .practice: drawPractice()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: CGSize { Self.canvas }

    override func layoutSubviews() {
        super.layoutSubviews()
        glow.frame = bounds.insetBy(dx: -70, dy: -60)
        glow.colors = [
            tint.withAlphaComponent(0.38).cgColor,
            tint.withAlphaComponent(0).cgColor
        ]
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        setNeedsLayout()
    }

    // MARK: - Entrance

    /// Pieces rise in one after another. Instant with Reduce Motion.
    func playEntrance() {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        for (index, piece) in pieces.enumerated() {
            piece.layer.removeAllAnimations()
            let resting = piece.transform
            piece.alpha = 0
            piece.transform = resting.translatedBy(x: 0, y: 18).scaledBy(x: 0.94, y: 0.94)
            UIView.animate(
                withDuration: 0.55, delay: 0.06 * Double(index),
                usingSpringWithDamping: 0.78, initialSpringVelocity: 0.4,
                options: [.allowUserInteraction, .beginFromCurrentState]
            ) {
                piece.alpha = 1
                piece.transform = resting
            }
        }
    }

    // MARK: - Scenes

    private func drawShow() {
        // Two cards fanned behind the Show panel.
        let panel = CGRect(x: 34, y: 38, width: 232, height: 158)
        for (angle, alpha) in [(-0.13, 0.35), (0.09, 0.6)] as [(CGFloat, CGFloat)] {
            let back = roundedBox(panel, radius: 24, color: tint.withAlphaComponent(alpha))
            back.transform = CGAffineTransform(rotationAngle: angle)
            add(back)
        }
        let front = roundedBox(panel, radius: 24, color: .tertiarySystemBackground)
        front.layer.borderWidth = 1
        front.layer.borderColor = UIColor.separator.cgColor
        add(front)

        let title = UILabel(frame: CGRect(x: 16, y: 12, width: 160, height: 20))
        title.text = String(localized: "My Show")
        title.font = .systemFont(ofSize: 15, weight: .bold)
        title.textColor = .label
        front.addSubview(title)
        let plus = symbol("plus.circle.fill", size: 18, color: tint)
        plus.frame = CGRect(x: panel.width - 34, y: 12, width: 20, height: 20)
        front.addSubview(plus)

        let cards: [(String, UIColor, UIColor)] = [
            ("photo", .systemOrange, .systemPink),
            ("play.fill", .systemPink, .systemPurple),
            ("globe", .systemBlue, .systemTeal),
            ("chart.bar.fill", .systemGreen, .systemMint),
            ("timer", .systemRed, .systemOrange),
            ("text.viewfinder", .systemIndigo, .systemPurple)
        ]
        let columns = 3, gap: CGFloat = 8, inset: CGFloat = 14
        let width = (panel.width - inset * 2 - gap * CGFloat(columns - 1)) / CGFloat(columns)
        let height = width * 0.72
        for (index, card) in cards.enumerated() {
            let column = CGFloat(index % columns), row = CGFloat(index / columns)
            let frame = CGRect(
                x: inset + column * (width + gap), y: 44 + row * (height + gap),
                width: width, height: height
            )
            front.addSubview(gradientCard(frame, from: card.1, to: card.2, symbolName: card.0))
        }
    }

    private func drawTV() {
        // TV with the live picture.
        let tvFrame = CGRect(x: 70, y: 18, width: 214, height: 132)
        let tv = roundedBox(tvFrame, radius: 14, color: UIColor(white: 0.08, alpha: 1))
        tv.layer.borderWidth = 1
        tv.layer.borderColor = UIColor(white: 1, alpha: 0.16).cgColor
        let screen = gradientCard(
            tv.bounds.insetBy(dx: 6, dy: 6), from: .systemTeal, to: .systemBlue, symbolName: "photo",
            symbolSize: 34, radius: 9
        )
        tv.addSubview(screen)
        let stand = roundedBox(CGRect(x: 167, y: 150, width: 20, height: 12), radius: 2, color: .systemGray3)
        let foot = roundedBox(CGRect(x: 147, y: 160, width: 60, height: 6), radius: 3, color: .systemGray3)
        add(tv)
        add(stand)
        add(foot)

        // Phone with the same card outlined in blue (blue = on the TV).
        let phoneFrame = CGRect(x: 18, y: 86, width: 84, height: 144)
        let phone = phoneBody(phoneFrame)
        let tileWidth: CGFloat = 30, tileHeight: CGFloat = 24
        let tiles: [(UIColor, UIColor, String)] = [
            (.systemTeal, .systemBlue, "photo"), (.systemPink, .systemPurple, "play.fill"),
            (.systemOrange, .systemRed, "timer"), (.systemGreen, .systemMint, "chart.bar.fill"),
            (.systemIndigo, .systemPurple, "globe"), (.systemYellow, .systemOrange, "text.viewfinder")
        ]
        for (index, tile) in tiles.enumerated() {
            let column = CGFloat(index % 2), row = CGFloat(index / 2)
            let frame = CGRect(x: 9 + column * (tileWidth + 6), y: 22 + row * (tileHeight + 7),
                               width: tileWidth, height: tileHeight)
            let card = gradientCard(frame, from: tile.0, to: tile.1, symbolName: tile.2, symbolSize: 10, radius: 5)
            if index == 0 {
                card.layer.borderWidth = 2
                card.layer.borderColor = UIColor.systemBlue.cgColor
            }
            phone.addSubview(card)
        }
        add(phone)

        // AirPlay badge between them.
        let badge = UIView(frame: CGRect(x: 94, y: 150, width: 46, height: 46))
        badge.backgroundColor = tint
        badge.layer.cornerRadius = 23
        badge.layer.borderWidth = 3
        badge.layer.borderColor = UIColor.systemBackground.cgColor
        let airplay = symbol("airplayvideo", size: 20, color: .white)
        airplay.frame = badge.bounds
        badge.addSubview(airplay)
        add(badge)
    }

    private func drawPractice() {
        // A TV waiting, dashed and dim: there is no TV yet.
        let tvFrame = CGRect(x: 168, y: 34, width: 118, height: 74)
        let waiting = UIView(frame: tvFrame)
        let dash = CAShapeLayer()
        dash.path = UIBezierPath(roundedRect: waiting.bounds, cornerRadius: 10).cgPath
        dash.fillColor = UIColor.clear.cgColor
        dash.strokeColor = UIColor.tertiaryLabel.cgColor
        dash.lineWidth = 2
        dash.lineDashPattern = [6, 5]
        waiting.layer.addSublayer(dash)
        let later = UILabel(frame: waiting.bounds)
        later.text = String(localized: "TV later")
        later.font = .systemFont(ofSize: 13, weight: .semibold)
        later.textColor = .tertiaryLabel
        later.textAlignment = .center
        waiting.addSubview(later)
        add(waiting)

        // The phone, playing the Show by itself.
        let phone = phoneBody(CGRect(x: 40, y: 19, width: 126, height: 198))
        let hero = gradientCard(
            CGRect(x: 10, y: 26, width: 106, height: 64), from: tint, to: .systemPink,
            symbolName: "play.fill", symbolSize: 22, radius: 8
        )
        phone.addSubview(hero)
        let tiles: [(UIColor, UIColor, String)] = [
            (tint, .systemPink, "play.fill"), (.systemTeal, .systemBlue, "photo"),
            (.systemGreen, .systemMint, "chart.bar.fill"), (.systemIndigo, .systemPurple, "globe")
        ]
        for (index, tile) in tiles.enumerated() {
            let column = CGFloat(index % 2), row = CGFloat(index / 2)
            let frame = CGRect(x: 10 + column * 56, y: 100 + row * 46, width: 50, height: 38)
            let card = gradientCard(frame, from: tile.0, to: tile.1, symbolName: tile.2, symbolSize: 13, radius: 6)
            if index == 0 {
                card.layer.borderWidth = 2
                card.layer.borderColor = UIColor.systemBlue.cgColor
            }
            phone.addSubview(card)
        }
        add(phone)

        // "Works right here" pill.
        let pill = UIView(frame: CGRect(x: 138, y: 150, width: 148, height: 40))
        pill.backgroundColor = .systemGreen
        pill.layer.cornerRadius = 20
        pill.layer.borderWidth = 3
        pill.layer.borderColor = UIColor.systemBackground.cgColor
        let check = symbol("checkmark", size: 14, color: .white)
        check.frame = CGRect(x: 14, y: 0, width: 18, height: pill.bounds.height)
        pill.addSubview(check)
        let words = UILabel(frame: CGRect(x: 36, y: 0, width: 106, height: pill.bounds.height))
        words.text = String(localized: "No TV needed")
        words.font = .systemFont(ofSize: 14, weight: .bold)
        words.textColor = .white
        pill.addSubview(words)
        add(pill)
    }

    // MARK: - Pieces

    private func add(_ piece: UIView) {
        addSubview(piece)
        pieces.append(piece)
    }

    private func roundedBox(_ frame: CGRect, radius: CGFloat, color: UIColor) -> UIView {
        let box = UIView(frame: frame)
        box.backgroundColor = color
        box.layer.cornerRadius = radius
        box.layer.cornerCurve = .continuous
        return box
    }

    private func phoneBody(_ frame: CGRect) -> UIView {
        let phone = roundedBox(frame, radius: 20, color: .secondarySystemBackground)
        phone.layer.borderWidth = 3
        phone.layer.borderColor = UIColor.label.withAlphaComponent(0.85).cgColor
        let island = roundedBox(
            CGRect(x: frame.width / 2 - 14, y: 7, width: 28, height: 8), radius: 4, color: .label
        )
        phone.addSubview(island)
        phone.layer.shadowColor = UIColor.black.cgColor
        phone.layer.shadowOpacity = 0.25
        phone.layer.shadowRadius = 14
        phone.layer.shadowOffset = CGSize(width: 0, height: 8)
        return phone
    }

    private func symbol(_ name: String, size: CGFloat, color: UIColor) -> UIImageView {
        let view = UIImageView(image: UIImage(systemName: name))
        view.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: size, weight: .bold)
        view.tintColor = color
        view.contentMode = .center
        return view
    }

    private func gradientCard(
        _ frame: CGRect, from: UIColor, to: UIColor, symbolName: String,
        symbolSize: CGFloat = 16, radius: CGFloat = 8
    ) -> UIView {
        let card = GradientCardView(frame: frame, from: from, to: to)
        card.layer.cornerRadius = radius
        card.layer.cornerCurve = .continuous
        card.clipsToBounds = true
        let mark = symbol(symbolName, size: symbolSize, color: UIColor.white.withAlphaComponent(0.92))
        mark.frame = card.bounds
        mark.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        card.addSubview(mark)
        return card
    }
}

/// A card filled corner to corner with a two-colour gradient.
private final class GradientCardView: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }

    init(frame: CGRect, from: UIColor, to: UIColor) {
        super.init(frame: frame)
        guard let gradient = layer as? CAGradientLayer else { return }
        gradient.colors = [from.cgColor, to.cgColor]
        gradient.startPoint = CGPoint(x: 0, y: 0)
        gradient.endPoint = CGPoint(x: 1, y: 1)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
