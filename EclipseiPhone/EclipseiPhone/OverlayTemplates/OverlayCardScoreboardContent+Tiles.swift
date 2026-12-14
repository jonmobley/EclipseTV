//
//  OverlayCardScoreboardContent+Tiles.swift
//  Eclipse (iPhone/iPad port of the Mac file of the same name;
//  keep the Codable shapes identical to EclipsePro)
//
//  Description: Team Tiles layout — two to four coloured tiles side by side,
//               each with the team name over a big score.
//  Thread Safety: Main thread only - SwiftUI view component.
//

import SwiftUI

// MARK: - Tiles Board

extension OverlayCardScoreboardContent {

    private enum TileMetric {
        static let minWidth: CGFloat = 210
        static let spacing: CGFloat = 16
        static let cornerRadius: CGFloat = 22
        static let verticalPadding: CGFloat = 18
        static let horizontalPadding: CGFloat = 26
    }

    /// The teams as tiles, in slot order.
    @ViewBuilder
    var tilesBoard: some View {
        let teams = OverlayCardTemplate.scoreboardTeams(
            from: config.fields, limit: OverlayCardTemplate.TeamBoardKey.maxTiles
        )
        if teams.isEmpty {
            emptyTeamsLabel
        } else {
            HStack(spacing: TileMetric.spacing * scale) {
                ForEach(teams, id: \.index) { team in
                    teamTile(team)
                }
            }
        }
    }

    private func teamTile(_ team: OverlayCardTemplate.ScoreboardTeam) -> some View {
        VStack(spacing: 2 * scale) {
            Text(team.name.uppercased())
                .font(.system(size: OverlayCardTheme.TypeScale.label(for: style) * scale,
                              weight: .bold, design: style.fontDesign.design))
                .tracking(OverlayCardTheme.TypeScale.labelTracking * scale)
                .foregroundColor(labelColor(.white))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .allowsHitTesting(false)
            scoreValue(team.score, key: team.scoreKey,
                       fontSize: OverlayCardTheme.TypeScale.display(for: style) * scale,
                       color: .white)
        }
        .padding(.vertical, TileMetric.verticalPadding * scale)
        .padding(.horizontal, TileMetric.horizontalPadding * scale)
        .frame(minWidth: TileMetric.minWidth * scale)
        .background(
            RoundedRectangle(cornerRadius: TileMetric.cornerRadius * scale, style: .continuous)
                .fill(labelColor(ScoreboardTeamPalette.color(for: team.index)))
                .allowsHitTesting(false)
        )
    }
}
