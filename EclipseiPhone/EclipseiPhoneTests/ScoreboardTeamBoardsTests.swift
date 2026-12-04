//
//  ScoreboardTeamBoardsTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//
//  Race to the Finish and Team Tiles: the two team boards the Mac's Score
//  button can save as a card. The iPhone has to know both kinds, or a board
//  saved on the Mac never appears in the synced show.
//

import Foundation
import Testing
@testable import EclipseiPhone

struct ScoreboardTeamBoardsTests {

    private typealias Template = OverlayCardTemplate
    private typealias Key = OverlayCardTemplate.ScoreboardKey
    private typealias BoardKey = OverlayCardTemplate.TeamBoardKey

    @Test func theMacsKindNamesAreKnown() {
        #expect(OverlayCardTemplateKind(rawValue: "scoreboardRace") == .scoreboardRace)
        #expect(OverlayCardTemplateKind(rawValue: "scoreboardTiles") == .scoreboardTiles)
    }

    @Test func bothBoardsAreScoreboardsWithATemplate() {
        for kind in [OverlayCardTemplateKind.scoreboardRace, .scoreboardTiles] {
            #expect(kind.usesScoreboardLayout)
            #expect(Template.all.contains { $0.kind == kind })
        }
    }

    @Test func aCardSavedOnTheMacIsRead() throws {
        let json = """
        {"corner":"topTrailing","fields":{"goal":"10","marker":"car",\
        "player1Name":"Owls","player1Score":"7","player2Name":"Foxes","player2Score":"4"},\
        "template":"scoreboardRace"}
        """
        let config = try #require(OverlayCardConfig.fromSyncJSON(json))
        #expect(config.template == .scoreboardRace)
        let teams = Template.scoreboardTeams(from: config.fields, limit: Key.maxPlayers)
        #expect(teams.map(\.name) == ["Owls", "Foxes"])
        #expect(teams.map(\.score) == [7, 4])
    }

    @Test func raceGoalDefaultsAndClamps() {
        #expect(Template.raceGoal([:]) == BoardKey.defaultGoal)
        #expect(Template.raceGoal([BoardKey.goal: "0"]) == BoardKey.defaultGoal)
        #expect(Template.raceGoal([BoardKey.goal: "25"]) == 25)
        #expect(Template.raceGoal([BoardKey.goal: "5000"]) == BoardKey.maxGoal)
    }

    @Test func raceProgressStopsAtTheFinishLine() {
        #expect(Template.raceProgress(score: 5, goal: 10) == 0.5)
        #expect(Template.raceProgress(score: 14, goal: 10) == 1)
        #expect(Template.raceProgress(score: -2, goal: 10) == 0)
    }

    @Test func raceWinnerIsTheHighestFinisherEarlierSlotOnATie() {
        let teams = [
            Template.ScoreboardTeam(index: 1, name: "A", score: 9),
            Template.ScoreboardTeam(index: 2, name: "B", score: 12),
            Template.ScoreboardTeam(index: 3, name: "C", score: 12)
        ]
        #expect(Template.raceWinnerIndex(teams, goal: 10) == 2)
        #expect(Template.raceWinnerIndex(teams, goal: 20) == nil)
    }

    @Test func raceMarkerFallsBackToCar() {
        #expect(Template.raceMarker([:]) == .car)
        #expect(Template.raceMarker([BoardKey.marker: "plane"]) == .plane)
        #expect(Template.raceMarker([BoardKey.marker: "rocket"]) == .car)
    }

    @Test func teamsSkipEmptySlots() {
        let fields = [Key.playerName(1): "Lions", Key.playerName(3): "Bears", Key.playerScore(3): "4"]
        let teams = Template.scoreboardTeams(from: fields, limit: Key.maxPlayers)
        #expect(teams.map(\.index) == [1, 3])
        #expect(teams.map(\.score) == [0, 4])
    }

    @Test func tilesTakeAtMostFourTeams() {
        #expect(Template.maxTeams(for: .scoreboardTiles) == 4)
        #expect(Template.maxTeams(for: .scoreboardRace) == Key.maxPlayers)
    }
}
