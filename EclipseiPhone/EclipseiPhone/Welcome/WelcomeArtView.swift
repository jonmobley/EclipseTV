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
    /// A phone sending its blue (live) card to a screen (TV, projector, display).
    case screen
    /// A phone playing the Show on its own, no screen needed.
    case practice
}

/// Small drawn scenes for the welcome, built from plain views so they follow
/// light / dark mode and need no image files. Fixed 300×236 canvas.
final class WelcomeArtView: UIView {

    static let canvas = CGSize(width: 300, height: 236)

    private let art: WelcomeArt
    private let tint: UIColor
    /// The scene's parts, back to front, each with its resting transform and
    /// how far it drifts while the page slides (bigger = nearer the viewer).
    private var pieces: [(view: UIView, resting: CGAffineTransform, depth: CGFloat)] = []
    /// Sideways drift, in points, of a depth-1 piece one whole page away.
    private static let parallaxDistance: CGFloat = 64
    /// Last value given to `setScrollPosition`, so the entrance ends where the page is.
    private var scrollPosition: CGFloat = 0
    /// Hidden and waiting for `playEntrance`: layout passes must not show the parts early.
    private var isEntranceReady = false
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
        case .screen: drawScreen()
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

    // MARK: - Motion

    /// Where this page sits while the pager moves: 0 when centred, -1 one page
    /// to the left, 1 one page to the right. The parts drift at different speeds
    /// (nearer ones further) and the picture fades towards the edges, so the
    /// scene assembles as it slides in and comes apart as it leaves, following
    /// the finger both ways. Still with Reduce Motion.
    func setScrollPosition(_ position: CGFloat) {
        let clamped = UIAccessibility.isReduceMotionEnabled ? 0 : min(max(position, -1), 1)
        let moved = abs(clamped - scrollPosition) > 0.0005
        scrollPosition = clamped
        // Layout passes report the same position again: leave a waiting or
        // running entrance alone. A real slide takes over from it.
        let entranceRunning = pieces.contains { $0.view.layer.animationKeys() != nil }
        guard !isEntranceReady, moved || !entranceRunning else { return }
        for piece in pieces {
            // A swipe that starts mid-entrance takes over from it.
            piece.view.layer.removeAllAnimations()
            piece.view.alpha = 1
            piece.view.transform = transform(for: piece, position: clamped, rise: 0)
        }
        alpha = 1 - abs(clamped) * 0.7
    }

    /// Hides the parts just below where they rest, ready for `playEntrance`.
    /// Called before the welcome slides up, so nothing is seen and then snatched away.
    func prepareEntrance() {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        isEntranceReady = true
        for piece in pieces {
            piece.view.layer.removeAllAnimations()
            piece.view.alpha = 0
            piece.view.transform = transform(for: piece, position: scrollPosition, rise: Self.entranceRise)
        }
    }

    /// The parts rise into place one after another, easing to a stop with no
    /// bounce. Does nothing unless `prepareEntrance` hid them first.
    func playEntrance() {
        guard isEntranceReady else { return }
        isEntranceReady = false
        for (index, piece) in pieces.enumerated() {
            UIView.animate(
                withDuration: 0.7, delay: 0.08 * Double(index),
                usingSpringWithDamping: 1, initialSpringVelocity: 0,
                options: [.allowUserInteraction, .curveEaseOut]
            ) {
                piece.view.alpha = 1
                piece.view.transform = self.transform(for: piece, position: self.scrollPosition, rise: 0)
            }
        }
    }

    private static let entranceRise: CGFloat = 16

    /// Resting transform, then a move in the canvas's own directions (so a tilted
    /// card still drifts straight across, not along its tilt).
    private func transform(
        for piece: (view: UIView, resting: CGAffineTransform, depth: CGFloat),
        position: CGFloat, rise: CGFloat
    ) -> CGAffineTransform {
        let drift = position * piece.depth * Self.parallaxDistance
        return piece.resting.concatenating(CGAffineTransform(translationX: drift, y: rise * (0.6 + piece.depth * 0.4)))
    }

    // MARK: - Scenes

    private func drawShow() {
        // Two cards fanned behind the Show panel.
        let panel = CGRect(x: 34, y: 38, width: 232, height: 158)
        for (angle, alpha) in [(-0.13, 0.35), (0.09, 0.6)] as [(CGFloat, CGFloat)] {
            let back = roundedBox(panel, radius: 24, color: tint.withAlphaComponent(alpha))
            back.transform = CGAffineTransform(rotationAngle: angle)
            add(back, depth: angle < 0 ? 0.15 : 0.4)
        }
        let front = roundedBox(panel, radius: 24, color: .tertiarySystemBackground)
        front.layer.borderWidth = 1
        front.layer.borderColor = UIColor.separator.cgColor
        add(front, depth: 0.75)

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

    private func drawScreen() {
        // The screen (TV, projector, display) with the live picture.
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
        // The stand moves with the screen it holds up.
        add(tv, depth: 0.25)
        add(stand, depth: 0.25)
        add(foot, depth: 0.25)

        // Phone with the same card outlined in blue (blue = on the screen).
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
        add(phone, depth: 0.8)

        // AirPlay badge between them.
        let badge = UIView(frame: CGRect(x: 94, y: 150, width: 46, height: 46))
        badge.backgroundColor = tint
        badge.layer.cornerRadius = 23
        badge.layer.borderWidth = 3
        badge.layer.borderColor = UIColor.systemBackground.cgColor
        let airplay = symbol("airplayvideo", size: 20, color: .white)
        airplay.frame = badge.bounds
        badge.addSubview(airplay)
        add(badge, depth: 1.15)
    }

    private func drawPractice() {
        // A screen waiting, dashed and dim: there is none yet.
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
        later.text = String(localized: "Screen later")
        later.font = .systemFont(ofSize: 13, weight: .semibold)
        later.textColor = .tertiaryLabel
        later.textAlignment = .center
        waiting.addSubview(later)
        add(waiting, depth: 0.25)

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
        add(phone, depth: 0.75)

        // "Works right here" pill, sized to its words, right edge at 286.
        let pillWords = String(localized: "No screen needed")
        let pillFont = UIFont.systemFont(ofSize: 14, weight: .bold)
        let wordsWidth = ceil((pillWords as NSString).size(withAttributes: [.font: pillFont]).width)
        let pillWidth = 36 + wordsWidth + 16
        let pill = UIView(frame: CGRect(x: 286 - pillWidth, y: 150, width: pillWidth, height: 40))
        pill.backgroundColor = .systemGreen
        pill.layer.cornerRadius = 20
        pill.layer.borderWidth = 3
        pill.layer.borderColor = UIColor.systemBackground.cgColor
        let check = symbol("checkmark", size: 14, color: .white)
        check.frame = CGRect(x: 14, y: 0, width: 18, height: pill.bounds.height)
        pill.addSubview(check)
        let words = UILabel(frame: CGRect(x: 36, y: 0, width: wordsWidth, height: pill.bounds.height))
        words.text = pillWords
        words.font = pillFont
        words.textColor = .white
        pill.addSubview(words)
        add(pill, depth: 1.15)
    }

    // MARK: - Pieces

    private func add(_ piece: UIView, depth: CGFloat) {
        addSubview(piece)
        pieces.append((piece, piece.transform, depth))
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
