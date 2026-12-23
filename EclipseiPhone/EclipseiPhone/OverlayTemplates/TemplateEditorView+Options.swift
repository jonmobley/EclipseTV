//
//  TemplateEditorView+Options.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//
//  Description: Layout options in the card editor that used to be separate
//               templates: points or series wins, period and clock on a
//               scoreboard, the role band on name cards, and the icon and
//               small-line position on text cards. Same words as the Mac.
//  Thread Safety: Main thread only - SwiftUI view helpers.
//

import SwiftUI

// MARK: - Layout Options

extension TemplateEditorView {

    private typealias Key = OverlayCardTemplate.ScoreboardKey

    /// Points or Series Wins, above the teams.
    var countSection: some View {
        Section("Count") {
            Picker("Count", selection: boardOption(\.countsWins)) {
                Text("Points").tag(false)
                Text("Series Wins").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }

    /// The options of this template; nothing for one that has none.
    @ViewBuilder
    var layoutOptionsSection: some View {
        if draft.startingKind.isTwoTeamBoard {
            if !draft.boardOptions.countsWins {
                Section("Show") { periodClockRows }
            }
        } else if draft.startingKind.isNameCard {
            Section("Layout") {
                Toggle("Role on a Colored Band", isOn: $draft.roleOnBand)
            }
        } else if draft.startingKind.offersTextLayoutOptions {
            Section("Layout") {
                iconPicker
                smallLinePicker
            }
        }
    }

    // MARK: - Scoreboard

    /// Period and clock, each a switch with its text under it while it is on.
    @ViewBuilder
    private var periodClockRows: some View {
        Toggle("Period", isOn: boardOption(\.showsPeriod))
        if draft.boardOptions.showsPeriod {
            fieldRow(OverlayCardField(key: Key.period, label: "Period Text",
                                      placeholder: "Q1 / Set 2 / Half", isSecure: false))
        }
        Toggle("Clock", isOn: boardOption(\.showsClock))
        if draft.boardOptions.showsClock {
            fieldRow(OverlayCardField(key: Key.clock, label: "Clock Text",
                                      placeholder: "12:00", isSecure: false))
        }
    }

    private func boardOption(
        _ option: WritableKeyPath<TwoTeamBoardOptions, Bool>
    ) -> Binding<Bool> {
        Binding(
            get: { draft.boardOptions[keyPath: option] },
            set: { isOn in
                var options = draft.boardOptions
                options[keyPath: option] = isOn
                draft.setBoardOptions(options)
            }
        )
    }

    // MARK: - Text Cards

    private var iconPicker: some View {
        Picker("Icon", selection: Binding(get: { draft.icon }, set: { draft.setIcon($0) })) {
            Text("None").tag(TextCardOptions.Icon?.none)
            ForEach(TextCardOptions.Icon.allCases) { icon in
                Label(icon.title, systemImage: icon.rawValue).tag(Optional(icon))
            }
        }
    }

    private var smallLinePicker: some View {
        LabeledContent("Small Line") {
            Picker("Small Line", selection: $draft.smallLineAbove) {
                Text("Below").tag(false)
                Text("Above").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        }
    }
}
