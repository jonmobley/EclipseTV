//
//  QuestPollHostViewController+Stage.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//
//  The parts of the host controls that come from polls made on queso.live:
//  the Black card, the presenter's notes, and what is covering the screen.
//

import LivePollKit
import UIKit

extension QuestPollHostViewController {

    /// Black chip, notes and "what's on screen" for the room as it is now.
    func refreshStage(_ session: LivePollSession) {
        let cover = session.effectiveDisplay.cover
        let isBlack = cover == .black
        if var config = blackButton.configuration {
            config.image = UIImage(systemName: isBlack ? "eye" : "rectangle.fill")
            config.baseForegroundColor = isBlack ? .systemYellow : .white
            blackButton.configuration = config
        }
        blackButton.accessibilityLabel = isBlack ? "Show Poll" : "Black"
        blackButton.accessibilityHint = isBlack
            ? "Takes the black screen down."
            : "Shows a black screen without changing the poll."
        refreshNotes(session)
    }

    func toggleBlack() {
        guard let session = QuestPollSessionStore.shared.session else { return }
        let isBlack = session.effectiveDisplay.cover == .black
        onAdvance?(.setDisplay(LivePollDisplayChange(cover: .some(isBlack ? nil : .black))))
    }

    // MARK: - Notes

    private func refreshNotes(_ session: LivePollSession) {
        loadNotesIfNeeded(deckId: session.deckId)
        let note = notesDeck?.presenterNote(phase: session.phase, questionIndex: session.questionIndex)
        notesView.text = note
        notesView.coverText = Self.coverText(session)
        notesView.isHidden = note == nil && notesView.coverText == nil
    }

    /// The poll's notes live in the saved poll, not the room, so they are
    /// fetched once per room. A failure just leaves the notes out.
    private func loadNotesIfNeeded(deckId: String?) {
        guard let deckId, notesDeckRequested != deckId else { return }
        notesDeckRequested = deckId
        Task { [weak self] in
            guard let deck = try? await LivePollAccountStore.client().deck(id: deckId) else { return }
            guard let self, self.notesDeckRequested == deckId else { return }
            self.notesDeck = deck
            if let session = QuestPollSessionStore.shared.session {
                self.refreshNotes(session)
            }
        }
    }

    /// "On screen: Black" or "On screen: Picture", while a cover hides the poll.
    static func coverText(_ session: LivePollSession) -> String? {
        switch session.effectiveDisplay.cover {
        case .black?:
            return "On screen: Black"
        case .insert(let id)?:
            let kind = session.stage?.insert(id: id)?.media.kind
            return kind == .video ? "On screen: Video" : "On screen: Picture"
        case nil:
            return nil
        }
    }
}

/// A quiet card with the presenter's note and, while the poll is covered,
/// what the big screen shows instead.
final class QuestPollNotesView: UIView {

    private let coverLabel = UILabel()
    private let headingLabel = UILabel()
    private let noteLabel = UILabel()

    var text: String? {
        didSet {
            noteLabel.text = text
            noteLabel.isHidden = text == nil
            headingLabel.isHidden = text == nil
        }
    }

    var coverText: String? {
        didSet {
            coverLabel.text = coverText
            coverLabel.isHidden = coverText == nil
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(white: 0.1, alpha: 1)
        layer.cornerRadius = 12

        coverLabel.font = .scaled(13, weight: .semibold, relativeTo: .footnote)
        coverLabel.textColor = .systemYellow
        coverLabel.adjustsFontForContentSizeCategory = true
        headingLabel.text = "NOTES"
        headingLabel.font = .scaled(13, weight: .semibold, relativeTo: .footnote)
        headingLabel.textColor = UIColor.white.withAlphaComponent(0.55)
        headingLabel.adjustsFontForContentSizeCategory = true
        noteLabel.font = .scaled(16, weight: .regular, relativeTo: .body)
        noteLabel.textColor = .white
        noteLabel.numberOfLines = 0
        noteLabel.adjustsFontForContentSizeCategory = true
        noteLabel.accessibilityIdentifier = "questpoll.host.notes"

        let stack = UIStackView(arrangedSubviews: [coverLabel, headingLabel, noteLabel])
        stack.axis = .vertical
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12)
        ])
        text = nil
        coverText = nil
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
