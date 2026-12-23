//
//  HeroScoreBoardTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//
//  The − / + row under the preview: which scores a scoreboard card offers, how
//  a tap and Clear Scores change it, and that the row eases in like the ribbon.
//

import Foundation
import Testing
@testable import EclipseiPhone

struct HeroScoreBoardTests {

    private func config(
        _ kind: OverlayCardTemplateKind, _ fields: [String: String]
    ) -> OverlayCardConfig {
        OverlayCardConfig(template: kind, fields: fields)
    }

    @Test func twoTeamsAreHomeAndAway() throws {
        let board = try #require(HeroScoreBoard(cardId: UUID(), config: config(
            .scoreboardVersus, ["homeName": "Eagles", "homeScore": "12"]
        )))
        #expect(board.entries.map(\.name) == ["Eagles", "Away"])
        #expect(board.entries.map(\.score) == [12, 0])
        #expect(board.entries.map(\.key) == ["homeScore", "awayScore"])
    }

    @Test func aSeriesScoresWins() throws {
        let board = try #require(HeroScoreBoard(cardId: UUID(), config: config(
            .scoreboardSeries, ["homeWins": "3"]
        )))
        #expect(board.entries.map(\.key) == ["homeWins", "awayWins"])
    }

    @Test func aLeaderboardOffersOnlyNamedPlayers() throws {
        let board = try #require(HeroScoreBoard(cardId: UUID(), config: config(
            .scoreboardPlayers,
            ["player1Name": "Ann", "player3Name": "Bo", "player3Score": "7"]
        )))
        #expect(board.entries.map(\.key) == ["player1Score", "player3Score"])
        #expect(HeroScoreBoard(cardId: UUID(), config: config(.scoreboardPlayers, [:])) == nil)
    }

    @Test func otherCardsHaveNoScores() {
        #expect(HeroScoreBoard(cardId: UUID(), config: config(.titleSubtitle, [:])) == nil)
    }

    @Test func aTapStaysBetweenZeroAnd999() {
        let start = config(.scoreboardVersus, ["homeScore": "0", "awayScore": "999"])
        #expect(HeroScoreBoard.adjusting(start, key: "homeScore", delta: -1).fields["homeScore"] == "0")
        #expect(HeroScoreBoard.adjusting(start, key: "homeScore", delta: 1).fields["homeScore"] == "1")
        #expect(HeroScoreBoard.adjusting(start, key: "awayScore", delta: 1).fields["awayScore"] == "999")
    }

    @Test func clearingZeroesScoresAndKeepsNames() {
        let cleared = HeroScoreBoard.clearing(config(
            .scoreboardMatch,
            ["homeName": "Eagles", "homeScore": "12", "awayScore": "9", "period": "Q4"]
        ))
        #expect(cleared.fields == [
            "homeName": "Eagles", "homeScore": "0", "awayScore": "0", "period": "Q4"
        ])
    }

    @Test func theScoreRowEasesInAndOutUnderAVisiblePreview() {
        let off = LiveChromeState(heroVisible: true, ribbonDocked: false)
        let on = LiveChromeState(heroVisible: true, ribbonDocked: false, scoreRowDocked: true)
        #expect(LiveChromeState.animatesRibbonTransition(from: off, to: on))
        #expect(LiveChromeState.animatesRibbonTransition(from: on, to: off))
    }
}
