//
//  OverlayCardScoreboardContent+Race.swift
//  Eclipse (iPhone/iPad port of the Mac file of the same name;
//  keep the Codable shapes identical to EclipsePro)
//
//  Description: Race to the Finish layout — one lane per team, a marker that
//               moves toward the finish flag as the score climbs, and a
//               trophy on the winner.
//  Thread Safety: Main thread only - SwiftUI view component.
//

import SwiftUI

// MARK: - Race Board

extension OverlayCardScoreboardContent {

    private enum RaceMetric {
        /// Length of every lane at 1080p.
        static let laneWidth: CGFloat = 520
        static let laneHeight: CGFloat = 12
        static let markerSize: CGFloat = 40
        static let nameWidth: CGFloat = 170
        static let scoreWidth: CGFloat = 70
        static let rowSpacing: CGFloat = 18
        static let trackOpacity = 0.16
        static let finishOpacity = 0.7
    }

    /// Title ("Race to 10" by default) over a lane per team.
    @ViewBuilder
    var raceBoard: some View {
        let key = OverlayCardTemplate.ScoreboardKey.self
        let goal = OverlayCardTemplate.raceGoal(config.fields)
        let teams = OverlayCardTemplate.scoreboardTeams(from: config.fields, limit: key.maxPlayers)
        let winner = OverlayCardTemplate.raceWinnerIndex(teams, goal: goal)
        let title = OverlayCardTemplate.trimmed(config.fields, key.boardTitle) ?? "Race to \(goal)"
        VStack(alignment: .leading, spacing: RaceMetric.rowSpacing * scale) {
            boardLabel(title)
                .frame(maxWidth: .infinity, alignment: .center)
            if teams.isEmpty {
                emptyTeamsLabel
            } else {
                ForEach(teams, id: \.index) { team in
                    raceLane(team, goal: goal, isWinner: team.index == winner)
                }
            }
        }
    }

    private func raceLane(
        _ team: OverlayCardTemplate.ScoreboardTeam,
        goal: Int,
        isWinner: Bool
    ) -> some View {
        let color = ScoreboardTeamPalette.color(for: team.index)
        return HStack(spacing: OverlayCardTheme.Space.inlineGap * scale) {
            HStack(spacing: 6 * scale) {
                if isWinner {
                    Image(systemName: "trophy.fill")
                        .foregroundColor(labelColor(style.resolvedAccent.color))
                }
                Text(team.name)
                    .foregroundColor(labelColor(style.textColor.color))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .font(.system(size: style.subtitleSize * scale, weight: .semibold,
                          design: style.fontDesign.design))
            .frame(width: RaceMetric.nameWidth * scale, alignment: .leading)
            .allowsHitTesting(false)
            laneTrack(progress: OverlayCardTemplate.raceProgress(score: team.score, goal: goal),
                      color: color)
            scoreValue(team.score, key: team.scoreKey, fontSize: style.titleSize * scale)
                .frame(width: RaceMetric.scoreWidth * scale, alignment: .trailing)
        }
    }

    /// The lane, its coloured progress, the moving marker and the finish flag.
    private func laneTrack(progress: Double, color: Color) -> some View {
        let width = RaceMetric.laneWidth * scale
        let marker = RaceMetric.markerSize * scale
        let travel = width - marker
        let raceMarker = OverlayCardTemplate.raceMarker(config.fields)
        return ZStack(alignment: .leading) {
            Capsule()
                .fill(labelColor(Color.white.opacity(RaceMetric.trackOpacity)))
                .frame(height: RaceMetric.laneHeight * scale)
            Capsule()
                .fill(labelColor(color))
                .frame(width: max(RaceMetric.laneHeight * scale, travel * progress + marker / 2),
                       height: RaceMetric.laneHeight * scale)
            Image(systemName: "flag.checkered")
                .font(.system(size: marker * 0.55, weight: .bold))
                .foregroundColor(labelColor(Color.white.opacity(RaceMetric.finishOpacity)))
                .frame(width: width, alignment: .trailing)
            Image(systemName: raceMarker.systemImage)
                .font(.system(size: marker * 0.7, weight: .bold))
                .scaleEffect(x: raceMarker.needsFlipToFaceFinish ? -1 : 1, y: 1)
                .foregroundColor(labelColor(color))
                .frame(width: marker, height: marker)
                .background(Circle().fill(labelColor(Color.black.opacity(0.35))))
                .offset(x: travel * progress)
        }
        .frame(width: width, height: marker)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: progress)
        .allowsHitTesting(false)
    }

    /// Hint on a board with no teams yet.
    var emptyTeamsLabel: some View {
        Text("Add teams")
            .font(.system(size: style.subtitleSize * scale, weight: .medium,
                          design: style.fontDesign.design))
            .foregroundColor(labelColor(style.subtitleColor.color.opacity(0.6)))
            .allowsHitTesting(false)
    }
}

// MARK: - ScoreboardTeamPalette

/// Fixed, friendly team colours, picked by slot so a team keeps its colour.
enum ScoreboardTeamPalette {

    private static let colors: [Color] = [
        Color(red: 0.98, green: 0.55, blue: 0.16),
        Color(red: 0.16, green: 0.71, blue: 0.75),
        Color(red: 0.55, green: 0.40, blue: 0.95),
        Color(red: 0.93, green: 0.30, blue: 0.52),
        Color(red: 0.36, green: 0.78, blue: 0.36),
        Color(red: 0.96, green: 0.78, blue: 0.20)
    ]

    /// The colour of team slot `index` (1-based; wraps past six).
    static func color(for index: Int) -> Color {
        colors[(max(1, index) - 1) % colors.count]
    }

    /// The colour picked on the Mac for team slot `slot` of a board.
    /// - Parameters:
    ///   - fields: The board's fields.
    ///   - slot: 1-based team slot.
    /// - Returns: nil when none is picked or the value is not "RRGGBB".
    static func pickedColor(_ fields: [String: String], slot: Int) -> Color? {
        let raw = OverlayCardTemplate.trimmed(
            fields, OverlayCardTemplate.ScoreboardKey.playerColor(slot)
        )
        guard let hex = raw?.replacingOccurrences(of: "#", with: ""),
              hex.count == 6, hex.allSatisfy(\.isHexDigit),
              let value = UInt32(hex, radix: 16) else { return nil }
        func channel(_ shift: UInt32) -> Double { Double(value >> shift & 0xFF) / 255 }
        return Color(.sRGB, red: channel(16), green: channel(8), blue: channel(0), opacity: 1)
    }
}
