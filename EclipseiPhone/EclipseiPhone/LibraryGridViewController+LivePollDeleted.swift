//
//  LibraryGridViewController+LivePollDeleted.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import LivePollKit
import UIKit

// MARK: - A card whose poll was deleted

/// Pure rules for a Show card pointing at a poll that is no longer in the
/// account (deleted on this device, another device or the website).
enum QuestPollDeletedCard {

    static let alertTitle = "Poll Deleted"
    static let replaceTitle = "Choose Another Poll…"

    /// True when the account's poll list was read and does not hold `pollId`.
    static func isDeleted(pollId: String, in decks: [LivePollDeckSummary]) -> Bool {
        !decks.contains { $0.id == pollId }
    }

    /// What the card's owner is told.
    static func message(title: String) -> String {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let subject = name.isEmpty ? "This card's poll" : "“\(name)”"
        return "\(subject) is no longer in your Eclipse Polls account. "
            + "Choose another poll for this card, or remove the card."
    }
}

extension LibraryGridViewController {

    /// Whether `item`'s poll is gone from the account. False when the list
    /// cannot be read, so a network failure never looks like a deleted poll.
    static func isQuestPollDeleted(_ item: ShowLivePoll) async -> Bool {
        guard !item.isQA else { return false }
        guard let decks = try? await LivePollAccountStore.client().listDecks() else {
            return false
        }
        return QuestPollDeletedCard.isDeleted(pollId: item.pollId, in: decks)
    }

    /// Says the poll was deleted and offers the card's Replace Poll list.
    func presentQuestPollDeleted(_ item: ShowLivePoll) {
        let alert = UIAlertController(
            title: QuestPollDeletedCard.alertTitle,
            message: QuestPollDeletedCard.message(title: item.title),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        let replace = UIAlertAction(
            title: QuestPollDeletedCard.replaceTitle, style: .default
        ) { [weak self] _ in
            self?.presentQuestPollPickerOrLink(mode: .replace(item.id))
        }
        alert.addAction(replace)
        alert.preferredAction = replace
        present(alert, animated: true)
    }
}
