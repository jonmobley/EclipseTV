//
//  OverlayCardGallery.swift
//  Eclipse (iPhone/iPad port of the Mac file of the same name;
//  keep the Codable shapes identical to EclipsePro)
//
//  Description: Which card templates the gallery offers, and how the rest fold
//               into them. Templates that drew the same card under another
//               name (Accent Bar / Speaker, Team vs Team / Match Board…) are
//               one tile; their differences are options in the editor. Every
//               `OverlayCardTemplateKind` still exists, so cards already in
//               shows, and other Eclipse apps, keep reading and drawing them.
//  Thread Safety: Value types - no shared mutable state.
//

import Foundation

// MARK: - Gallery

extension OverlayCardTemplate {

    /// The templates offered for a new card, in gallery order. Each one looks
    /// different from the others; near-copies are options, not tiles.
    static let gallery: [OverlayCardTemplate] = [
        wifi, qrCode,
        titleSubtitle, scripture,
        lowerThirdSpeaker,
        sponsorEndcard,
        socialHandle, pollPrompt, chatQuestion,
        scoreboardVersus, scoreboardPlayers, scoreboardRace, scoreboardTiles
    ]

    /// The gallery template whose editor makes (and edits) cards of `kind`.
    /// - Parameter kind: Any card kind, including ones no longer offered.
    /// - Returns: The merged template, or the kind's own when it stands alone.
    static func editorDescriptor(for kind: OverlayCardTemplateKind) -> OverlayCardTemplate {
        if kind.isNameCard { return lowerThirdSpeaker }
        if kind.isTwoTeamBoard { return scoreboardVersus }
        return descriptor(for: kind)
    }

    /// The names a card of `kind` is found by in a search: its template's, and
    /// those of the templates that were folded into it.
    /// - Parameter kind: Any card kind, including ones no longer offered.
    static func searchNames(for kind: OverlayCardTemplateKind) -> [String] {
        let own = descriptor(for: kind)
        let editor = editorDescriptor(for: kind)
        return [own.displayName, editor.displayName] + foldedNames(for: editor.kind)
    }

    /// Names people may still look for, by the tile that now makes them.
    private static func foldedNames(for kind: OverlayCardTemplateKind) -> [String] {
        switch kind {
        case .titleSubtitle:
            return ["Announcement", "Event Title", "Location / Room", "Term / Definition",
                    "Topic Bar", "Chapter / Segment", "Agenda Item", "Up Next", "Now Playing"]
        case .lowerThirdSpeaker:
            return ["Lower Third", "Accent Bar", "Nameplate", "Glass Strip", "Speaker", "Title"]
        case .socialHandle:
            return ["Subscribe / Follow"]
        case .scoreboardVersus:
            return ["Team vs Team", "Match Board", "Score + Clock", "Best of N", "Series"]
        case .scoreboardPlayers:
            return ["Leaderboard"]
        default:
            return []
        }
    }
}

// MARK: - Families

extension OverlayCardTemplateKind {

    /// Name / role / organization cards, all made by one "Name & Role" editor.
    var isNameCard: Bool {
        switch self {
        case .lowerThird, .lowerThirdSpeaker, .lowerThirdGlass, .lowerThirdBanner: return true
        default: return false
        }
    }

    /// Home / away scoreboards, all made by one "Scoreboard" editor.
    var isTwoTeamBoard: Bool {
        switch self {
        case .scoreboardVersus, .scoreboardMatch, .scoreboardClock, .scoreboardSeries: return true
        default: return false
        }
    }

    /// Cards whose editor offers the icon and small-line options.
    var offersTextLayoutOptions: Bool {
        self == .titleSubtitle || self == .socialHandle
    }

    /// Cards that can take themselves off the screen after a while.
    var supportsAutoRemove: Bool {
        self == .announcement || self == .titleSubtitle
    }
}

// MARK: - Text Card Options

/// Options of the plain text cards, kept in the card's fields so older apps
/// still read the card (they draw the template's own icon, small line below).
enum TextCardOptions {

    /// Field holding the chosen ``Icon``.
    static let iconKey = "icon"
    /// Field holding where the small line sits.
    static let smallLineKey = "smallLine"
    /// The ``smallLineKey`` value for above (unset means below).
    static let above = "above"

    /// The icons a text card can carry; raw values are SF Symbol names.
    enum Icon: String, CaseIterable, Identifiable {
        case text = "text.alignleft"
        case megaphone = "megaphone"
        case calendar = "calendar"
        case clock = "clock"
        case location = "mappin.circle.fill"
        case next = "forward.end.fill"
        case play = "play.fill"
        case music = "music.note"
        case book = "text.book.closed.fill"
        case at = "at"
        case bell = "bell.fill"
        case heart = "heart.fill"
        case star = "star.fill"
        case info = "info.circle.fill"

        var id: String { rawValue }

        /// Name in the editor's Icon menu.
        var title: String {
            switch self {
            case .text: return "Text"
            case .megaphone: return "Announcement"
            case .calendar: return "Calendar"
            case .clock: return "Clock"
            case .location: return "Location"
            case .next: return "Up Next"
            case .play: return "Play"
            case .music: return "Music"
            case .book: return "Book"
            case .at: return "At Sign"
            case .bell: return "Bell"
            case .heart: return "Heart"
            case .star: return "Star"
            case .info: return "Info"
            }
        }
    }

    /// The icon chosen for a card, or nil for its template's own.
    /// - Parameter config: The card's settings.
    static func icon(_ config: OverlayCardConfig) -> Icon? {
        guard config.template.offersTextLayoutOptions else { return nil }
        return config.fields[iconKey].flatMap(Icon.init(rawValue:))
    }

    /// Whether the small line is drawn as a label above the big one.
    /// - Parameter config: The card's settings.
    static func smallLineIsAbove(_ config: OverlayCardConfig) -> Bool {
        config.template.offersTextLayoutOptions && config.fields[smallLineKey] == above
    }
}

// MARK: - TwoTeamBoardOptions

/// What a two-team scoreboard shows besides names and scores.
///
/// The options pick the saved kind, so every app that reads the card already
/// knows how to draw it.
struct TwoTeamBoardOptions: Equatable {

    /// Counts games won in a series instead of points.
    var countsWins = false
    var showsPeriod = false
    var showsClock = false

    private typealias Key = OverlayCardTemplate.ScoreboardKey
    private typealias SeriesKey = OverlayCardTemplate.SeriesKey

    /// Text a part starts with when it is switched on and still empty, so
    /// the switch shows something at once.
    private static let startingPeriod = "Q1"
    private static let startingClock = "12:00"
    private static let startingSeries = "Best of 7"

    init() {}

    /// Reads the options of an existing board.
    /// - Parameters:
    ///   - kind: The board's kind.
    ///   - fields: The board's fields.
    init(kind: OverlayCardTemplateKind, fields: [String: String]) {
        countsWins = kind == .scoreboardSeries
        showsClock = kind == .scoreboardClock
        showsPeriod = kind == .scoreboardMatch
            || (showsClock && OverlayCardTemplate.trimmed(fields, Key.period) != nil)
    }

    /// The kind that draws these options.
    var kind: OverlayCardTemplateKind {
        if countsWins { return .scoreboardSeries }
        if showsClock { return .scoreboardClock }
        return showsPeriod ? .scoreboardMatch : .scoreboardVersus
    }

    /// Fills in what a newly switched-on option needs: starting text, and the
    /// scores carried between points and wins.
    /// - Parameters:
    ///   - fields: The draft's fields.
    ///   - old: The options before the change.
    /// - Returns: Updated fields.
    func preparing(_ fields: [String: String], from old: TwoTeamBoardOptions) -> [String: String] {
        var result = fields
        func start(_ key: String, _ text: String) {
            if OverlayCardTemplate.trimmed(result, key) == nil { result[key] = text }
        }
        if showsPeriod && !old.showsPeriod { start(Key.period, Self.startingPeriod) }
        if showsClock && !old.showsClock { start(Key.clock, Self.startingClock) }
        if countsWins && !old.countsWins {
            start(SeriesKey.seriesLabel, Self.startingSeries)
            result[SeriesKey.homeWins] = result[Key.homeScore]
            result[SeriesKey.awayWins] = result[Key.awayScore]
        } else if old.countsWins && !countsWins {
            result[Key.homeScore] = result[SeriesKey.homeWins]
            result[Key.awayScore] = result[SeriesKey.awayWins]
        }
        return result
    }

    /// The fields to save: whole-number scores, and nothing from a part that
    /// is switched off.
    /// - Parameter fields: The draft's fields.
    func normalized(_ fields: [String: String]) -> [String: String] {
        var result = fields
        let used = countsWins ? [SeriesKey.homeWins, SeriesKey.awayWins]
                              : [Key.homeScore, Key.awayScore]
        let unused = countsWins ? [Key.homeScore, Key.awayScore]
                                : [SeriesKey.homeWins, SeriesKey.awayWins, SeriesKey.seriesLabel]
        for key in used {
            result[key] = String(OverlayCardTemplate.scoreboardScore(from: result, key: key))
        }
        for key in unused { result[key] = nil }
        if countsWins || !showsPeriod { result[Key.period] = nil }
        if countsWins || !showsClock { result[Key.clock] = nil }
        return result
    }
}
