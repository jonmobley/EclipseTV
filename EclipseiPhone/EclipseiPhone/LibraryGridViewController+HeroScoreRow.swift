//
//  LibraryGridViewController+HeroScoreRow.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//
//  Description: Docks the score row under the preview while one of the open
//               Show's scoreboards is on screen, and saves each tap to its card
//               (the TV and the Mac follow, as with an edit).
//  Thread Safety: Main actor only.
//

import UIKit

// MARK: - Scores Under the Preview

extension LibraryGridViewController {

    /// Wires the row's buttons to the card store.
    func installHeroScoreRow() {
        heroScoreRow.onAdjust = { [weak self] key, delta in
            self?.adjustHeroScore(key: key, delta: delta)
        }
    }

    /// The board the row should score: the topmost live scoreboard of the open
    /// Show, under the same rules as touching it on the preview.
    var heroScoreBoardOnScreen: HeroScoreBoard? {
        guard allowsHeroOverlayAdjust, let showId = openShowId else { return nil }
        for overlay in LiveOverlayController.shared.rendered.reversed() {
            guard case .card(let card) = overlay, card.showId == showId,
                  let board = HeroScoreBoard(cardId: card.id, config: card.config)
            else { continue }
            return board
        }
        return nil
    }

    /// Height the row takes right now.
    var heroScoreRowHeight: CGFloat {
        showsLiveHero && presentedHeroScoreRow
            ? HeroScoreRowView.height
            : 0
    }

    /// Opens or parks the row. Runs in every chrome pass.
    func layoutHeroScoreRow() {
        let height = heroScoreRowHeight
        heroScoreRowHeightConstraint?.constant = height
        heroScoreRow.alpha = height > 0 ? 1 : 0
        heroScoreRow.isUserInteractionEnabled = height > 0
        if height > 0 {
            view.bringSubviewToFront(heroScoreRow)
        }
    }

    /// Reads the live scoreboard into the row. Every chrome pass starts here,
    /// so the row can never carry one Show's board into another.
    func refreshHeroScoreRow() {
        let board = heroScoreBoardOnScreen
        // A row on its way out keeps its last numbers while it slides shut.
        if let board { heroScoreRow.show(board) }
        presentedHeroScoreRow = board != nil
    }

    /// The scoreboard or its rules changed. Numbers update at once; the chrome
    /// only moves when the row appears or leaves, easing like the ribbon.
    func syncHeroScoreRow() {
        guard isViewLoaded else { return }
        let wasShowing = presentedHeroScoreRow
        refreshHeroScoreRow()
        if wasShowing != presentedHeroScoreRow { applyHeroChrome() }
    }

    private func adjustHeroScore(key: String, delta: Int) {
        guard let id = heroScoreRow.board?.cardId,
              heroScoreBoardOnScreen?.cardId == id,
              let card = TemplateCardStore.shared.card(id: id) else { return }
        TemplateCardStore.shared.update(
            id: id,
            config: HeroScoreBoard.adjusting(card.config, key: key, delta: delta)
        )
    }
}
