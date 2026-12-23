//
//  HeroScoreBoard.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//
//  Description: Which scores the − / + row under the preview offers for a
//               scoreboard card, and how one tap changes the card.
//  Thread Safety: Value types - no shared mutable state.
//

import Foundation

// MARK: - HeroScoreBoard

/// The adjustable scores of one scoreboard card.
struct HeroScoreBoard: Equatable {

    /// One team or player.
    struct Entry: Equatable {
        /// Card field holding the score.
        let key: String
        let name: String
        let score: Int
    }

    let cardId: UUID
    let entries: [Entry]

    /// Nil when the card is not a scoreboard or has no one to score.
    init?(cardId: UUID, config: OverlayCardConfig) {
        guard config.template.usesScoreboardLayout else { return nil }
        let entries = Self.entries(for: config)
        guard !entries.isEmpty else { return nil }
        self.cardId = cardId
        self.entries = entries
    }

    /// The card with one score moved by `delta` (held to 0…999).
    static func adjusting(
        _ config: OverlayCardConfig, key: String, delta: Int
    ) -> OverlayCardConfig {
        var updated = config
        updated.fields[key] = OverlayCardTemplate.adjustedScoreboardScore(
            config.fields[key] ?? "0", delta: delta
        )
        return updated
    }

    /// The card with every score back at zero; names and the rest are kept.
    static func clearing(_ config: OverlayCardConfig) -> OverlayCardConfig {
        var updated = config
        for entry in entries(for: config) {
            updated.fields[entry.key] = "0"
        }
        return updated
    }

    // MARK: - Private

    private static func entries(for config: OverlayCardConfig) -> [Entry] {
        typealias Key = OverlayCardTemplate.ScoreboardKey
        typealias Series = OverlayCardTemplate.SeriesKey
        let fields = config.fields

        func side(_ nameKey: String, _ fallback: String, _ scoreKey: String) -> Entry {
            Entry(
                key: scoreKey,
                name: OverlayCardTemplate.trimmed(fields, nameKey) ?? fallback,
                score: OverlayCardTemplate.scoreboardScore(from: fields, key: scoreKey)
            )
        }

        switch config.template {
        case .scoreboardVersus, .scoreboardMatch, .scoreboardClock:
            return [
                side(Key.homeName, "Home", Key.homeScore),
                side(Key.awayName, "Away", Key.awayScore)
            ]
        case .scoreboardSeries:
            return [
                side(Series.homeName, "Home", Series.homeWins),
                side(Series.awayName, "Away", Series.awayWins)
            ]
        default:
            let limit = OverlayCardTemplate.maxTeams(for: config.template)
            return OverlayCardTemplate.scoreboardTeams(from: fields, limit: limit).map {
                Entry(key: $0.scoreKey, name: $0.name, score: $0.score)
            }
        }
    }
}
