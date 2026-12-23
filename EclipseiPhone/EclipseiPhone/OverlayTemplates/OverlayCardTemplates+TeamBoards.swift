//
//  OverlayCardTemplates+TeamBoards.swift
//  Eclipse (iPhone/iPad port of the Mac file of the same name;
//  keep the Codable shapes identical to EclipsePro)
//
//  Description: Team scoreboard templates for classrooms and game nights —
//               Race to the Finish and Team Tiles — plus the shared helpers
//               for team rows and the race goal.
//               Descriptors only; layouts live in the
//               OverlayCardScoreboardContent+Race / +Tiles files.
//  Thread Safety: Value types - no shared mutable state.
//

import SwiftUI

// MARK: - Team Board Keys

extension OverlayCardTemplate {

    /// Extra field keys for the team boards and the digits look.
    ///
    /// Team names and scores reuse ``ScoreboardKey/playerName(_:)`` and
    /// ``ScoreboardKey/playerScore(_:)`` so the − / + controls, the editor
    /// rows and "add a team" work the same on every multi-team board.
    enum TeamBoardKey {
        /// Points a team needs to reach the finish line (Race).
        static let goal = "goal"
        /// Marker drawn on each race lane (a ``RaceMarker`` raw value).
        static let marker = "marker"
        /// "1" asks the Mac to draw scores as scoreboard digits (two-team
        /// boards only). The iPhone keeps the field and draws plain digits.
        static let digits = "digits"
        /// "0" takes away the plate behind the board, so only the names,
        /// scores and tiles draw (switched off on the Mac).
        static let plate = "plate"
        /// The ``plate`` value that hides it (unset draws the plate).
        static let plateHidden = "0"

        /// Goal used when none is set.
        static let defaultGoal = 10
        /// Highest goal the editor accepts.
        static let maxGoal = 999
        /// Most teams a Team Tiles board shows side by side.
        static let maxTiles = 4
    }

    /// The shape that runs along each race lane.
    enum RaceMarker: String, CaseIterable, Identifiable {
        case car
        case runner
        case plane
        case dot

        var id: String { rawValue }

        /// Name shown in the editor's picker.
        var title: String {
            switch self {
            case .car: return "Car"
            case .runner: return "Runner"
            case .plane: return "Plane"
            case .dot: return "Dot"
            }
        }

        /// SF Symbol drawn on the lane.
        var systemImage: String {
            switch self {
            case .car: return "car.side.fill"
            case .runner: return "figure.run"
            case .plane: return "airplane"
            case .dot: return "circle.fill"
            }
        }

        /// True when the symbol is drawn facing left and has to be flipped,
        /// because lanes run left to right toward the finish flag.
        var needsFlipToFaceFinish: Bool {
            switch self {
            case .car: return true
            case .runner, .plane, .dot: return false
            }
        }
    }

    // MARK: - Race to the Finish

    /// Teams race along lanes toward a goal; first past the line wins.
    static let scoreboardRace = OverlayCardTemplate(
        kind: .scoreboardRace,
        displayName: "Race to the Finish",
        menuIcon: "flag.checkered.2.crossed",
        cardIcon: "flag.checkered.2.crossed",
        category: .sports,
        fields: raceFields,
        previewFields: [
            ScoreboardKey.playerName(1): "Owls",
            ScoreboardKey.playerScore(1): "7",
            ScoreboardKey.playerName(2): "Foxes",
            ScoreboardKey.playerScore(2): "4",
            ScoreboardKey.playerName(3): "Bears",
            ScoreboardKey.playerScore(3): "9",
            TeamBoardKey.goal: "10",
            TeamBoardKey.marker: RaceMarker.car.rawValue
        ],
        defaultStyle: scoreboardDefaultStyle,
        title: { fields in
            trimmed(fields, ScoreboardKey.boardTitle) ?? "Race to \(raceGoal(fields))"
        },
        subtitle: { fields in teamNamesSubtitle(fields, limit: ScoreboardKey.maxPlayers) }
    )

    // MARK: - Team Tiles

    /// Two to four big coloured team tiles side by side.
    static let scoreboardTiles = OverlayCardTemplate(
        kind: .scoreboardTiles,
        displayName: "Team Tiles",
        menuIcon: "square.grid.2x2.fill",
        cardIcon: "square.grid.2x2.fill",
        category: .sports,
        fields: teamFields(count: TeamBoardKey.maxTiles),
        previewFields: [
            ScoreboardKey.playerName(1): "Lions",
            ScoreboardKey.playerScore(1): "12",
            ScoreboardKey.playerName(2): "Tigers",
            ScoreboardKey.playerScore(2): "15"
        ],
        defaultStyle: scoreboardDefaultStyle,
        title: { fields in
            teamNamesSubtitle(fields, limit: TeamBoardKey.maxTiles)
                ?? "Team Tiles"
        },
        subtitle: { _ in nil }
    )

    // MARK: - Field Builders

    private static var raceFields: [OverlayCardField] {
        [
            OverlayCardField(key: ScoreboardKey.boardTitle, label: "Title",
                             placeholder: "Race to 10", isSecure: false),
            OverlayCardField(key: TeamBoardKey.goal, label: "Finish Line",
                             placeholder: "10", isSecure: false)
        ] + teamFields(count: ScoreboardKey.maxPlayers)
    }

    private static func teamFields(count: Int) -> [OverlayCardField] {
        (1...count).flatMap { index in
            [
                OverlayCardField(key: ScoreboardKey.playerName(index), label: "Team \(index)",
                                 placeholder: "Name", isSecure: false),
                OverlayCardField(key: ScoreboardKey.playerScore(index), label: "Score \(index)",
                                 placeholder: "0", isSecure: false)
            ]
        }
    }

    private static func teamNamesSubtitle(
        _ fields: [String: String],
        limit: Int
    ) -> String? {
        let names = scoreboardTeams(from: fields, limit: limit).map(\.name)
        guard !names.isEmpty else { return nil }
        return names.joined(separator: " · ")
    }
}

// MARK: - Team Board Helpers

extension OverlayCardTemplate {

    /// One named team on a multi-team board.
    struct ScoreboardTeam: Equatable {
        /// 1-based slot (matches the `player{index}` field keys).
        let index: Int
        let name: String
        let score: Int
        /// Field key of this team's score.
        var scoreKey: String { ScoreboardKey.playerScore(index) }
    }

    /// Most teams a board of this kind shows.
    /// - Parameter kind: The board's template.
    /// - Returns: 4 for Team Tiles, 6 for every other multi-team board.
    static func maxTeams(for kind: OverlayCardTemplateKind) -> Int {
        kind == .scoreboardTiles ? TeamBoardKey.maxTiles : ScoreboardKey.maxPlayers
    }

    /// The named teams in slot order, skipping empty slots.
    /// - Parameters:
    ///   - fields: The card's fields.
    ///   - limit: Highest slot to read.
    /// - Returns: Teams with their parsed scores.
    static func scoreboardTeams(from fields: [String: String], limit: Int) -> [ScoreboardTeam] {
        (1...max(1, limit)).compactMap { index in
            guard let name = trimmed(fields, ScoreboardKey.playerName(index)) else { return nil }
            let score = scoreboardScore(from: fields, key: ScoreboardKey.playerScore(index))
            return ScoreboardTeam(index: index, name: name, score: score)
        }
    }

    /// The race's finish line, 1…999 (10 when unset or unreadable).
    /// - Parameter fields: The card's fields.
    static func raceGoal(_ fields: [String: String]) -> Int {
        guard let raw = trimmed(fields, TeamBoardKey.goal), let goal = Int(raw), goal > 0 else {
            return TeamBoardKey.defaultGoal
        }
        return min(goal, TeamBoardKey.maxGoal)
    }

    /// How far along its lane a score is, 0…1.
    /// - Parameters:
    ///   - score: The team's score.
    ///   - goal: The finish line.
    static func raceProgress(score: Int, goal: Int) -> Double {
        guard goal > 0 else { return 0 }
        return min(1, max(0, Double(score) / Double(goal)))
    }

    /// The winning team's slot: the highest score at or past the finish line
    /// (the earlier slot on a tie), or nil while no one has finished.
    /// - Parameters:
    ///   - teams: The board's teams.
    ///   - goal: The finish line.
    static func raceWinnerIndex(_ teams: [ScoreboardTeam], goal: Int) -> Int? {
        let finished = teams.filter { $0.score >= goal }
        guard let best = finished.map(\.score).max() else { return nil }
        return finished.first { $0.score == best }?.index
    }

    /// Whether a scoreboard draws the plate behind it (yes unless hidden).
    /// - Parameter fields: The card's fields.
    static func showsScoreboardPlate(_ fields: [String: String]) -> Bool {
        trimmed(fields, TeamBoardKey.plate) != TeamBoardKey.plateHidden
    }

    /// The race lane marker (Car when unset).
    /// - Parameter fields: The card's fields.
    static func raceMarker(_ fields: [String: String]) -> RaceMarker {
        trimmed(fields, TeamBoardKey.marker).flatMap(RaceMarker.init(rawValue:)) ?? .car
    }
}
