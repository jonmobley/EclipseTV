//
//  OverlayCardGalleryTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//
//  The merged text-card gallery: no near-duplicates, folded templates stay
//  findable and drawable, and the options that replaced them save the kind and
//  fields the Mac saves.
//

import Foundation
import Testing
import UIKit
@testable import EclipseiPhone

@MainActor
struct OverlayCardGalleryTests {

    private typealias Key = OverlayCardTemplate.ScoreboardKey
    private typealias SeriesKey = OverlayCardTemplate.SeriesKey

    // MARK: - Gallery

    @Test func nearDuplicatesAreOneTile() {
        let kinds = OverlayCardTemplate.gallery.map(\.kind)
        #expect(kinds.count == 13)
        #expect(Set(kinds).count == kinds.count)
        #expect(kinds.filter(\.isNameCard) == [.lowerThirdSpeaker])
        #expect(kinds.filter(\.isTwoTeamBoard) == [.scoreboardVersus])
        #expect(!kinds.contains(.announcement))
        #expect(!kinds.contains(.subscribeCta))
    }

    @Test func everyOldKindIsStillRegistered() {
        for kind in OverlayCardTemplateKind.allCases {
            #expect(OverlayCardTemplate.descriptor(for: kind).kind == kind)
        }
        #expect(OverlayCardTemplate.editorDescriptor(for: .announcement).kind == .announcement)
        #expect(OverlayCardTemplate.editorDescriptor(for: .lowerThirdGlass).kind == .lowerThirdSpeaker)
    }

    @Test func oldTemplateNamesFindTheMergedCard() {
        func finds(_ words: String, _ kind: OverlayCardTemplateKind) -> Bool {
            let config = OverlayCardConfig(template: kind, fields: [:])
            let card = ShowTemplateCard(showId: UUID(), name: "My card", config: config)
            return ShowGridItem.template(card).matchesSearch(words)
        }
        #expect(finds("my card", .scoreboardVersus))
        #expect(finds("match board", .scoreboardVersus))
        #expect(finds("best of", .scoreboardVersus))
        #expect(finds("scoreboard", .scoreboardMatch))
        #expect(finds("nameplate", .lowerThirdSpeaker))
        #expect(finds("announce", .titleSubtitle))
        #expect(finds("subscribe", .socialHandle))
        #expect(!finds("wi-fi", .titleSubtitle))
    }

    // MARK: - Scoreboard Options

    @Test func editingABoardWithoutChangesKeepsItsKindAndFields() {
        for kind in OverlayCardTemplateKind.allCases where kind.isTwoTeamBoard {
            var config = OverlayCardTemplate.descriptor(for: kind).sampleConfig
            config.fields[Key.playerColor(1)] = "3B82F6"
            let draft = TemplateCardDraft(editing: ShowTemplateCard(showId: UUID(), config: config))
            #expect(draft.config == config)
            #expect(draft.descriptor.displayName == "Scoreboard")
        }
    }

    @Test func periodAndClockPickTheKindAndClearTheirText() {
        var draft = TemplateCardDraft(newCardOf: .scoreboardVersus)
        draft.fields[Key.homeName] = "Owls"
        var options = draft.boardOptions
        options.showsPeriod = true
        draft.setBoardOptions(options)
        #expect(draft.config.template == .scoreboardMatch)
        #expect(draft.config.fields[Key.period] == "Q1")
        options.showsClock = true
        options.showsPeriod = false
        draft.setBoardOptions(options)
        #expect(draft.config.template == .scoreboardClock)
        #expect(draft.config.fields[Key.clock] == "12:00")
        #expect(draft.config.fields[Key.period] == nil)
        #expect(!draft.textFields.contains { $0.key == Key.clock || $0.key == Key.period })
    }

    @Test func scoresCarryBetweenPointsAndWins() {
        var draft = TemplateCardDraft(newCardOf: .scoreboardVersus)
        draft.fields[Key.homeScore] = "3"
        draft.fields[Key.awayScore] = "2"
        var options = draft.boardOptions
        options.countsWins = true
        draft.setBoardOptions(options)
        #expect(draft.config.template == .scoreboardSeries)
        #expect(draft.config.fields[SeriesKey.homeWins] == "3")
        #expect(draft.config.fields[SeriesKey.seriesLabel] == "Best of 7")
        #expect(draft.config.fields[Key.homeScore] == nil)
        #expect(draft.textFields.contains { $0.key == SeriesKey.seriesLabel })
        options.countsWins = false
        draft.setBoardOptions(options)
        #expect(draft.config.fields[Key.awayScore] == "2")
        #expect(draft.config.fields[SeriesKey.homeWins] == nil)
    }

    // MARK: - Name & Role

    @Test func roleBandPicksTheNameplateKind() {
        var draft = TemplateCardDraft(newCardOf: .lowerThirdSpeaker)
        #expect(draft.config.template == .lowerThirdSpeaker)
        draft.roleOnBand = true
        #expect(draft.config.template == .lowerThirdBanner)
        #expect(draft.textFields.contains { $0.key == OverlayCardTemplate.LowerThirdKey.org })
    }

    // MARK: - Text Options

    @Test func smallLineAboveBecomesTheLabel() {
        var draft = TemplateCardDraft(newCardOf: .titleSubtitle)
        draft.fields["title"] = "Keynote"
        draft.fields["subtitle"] = "Up Next"
        #expect(draft.config.standardCardLines.below == "Up Next")
        #expect(draft.config.standardCardLines.eyebrow == nil)
        draft.smallLineAbove = true
        #expect(draft.config.fields["smallLine"] == "above")
        #expect(draft.config.standardCardLines.eyebrow == "Up Next")
        #expect(draft.config.standardCardLines.big == "Keynote")
        #expect(draft.config.standardCardLines.below == nil)
        draft.smallLineAbove = false
        #expect(draft.config.fields["smallLine"] == nil)
    }

    @Test func iconIsStoredAndUnknownOnesFallBack() {
        var draft = TemplateCardDraft(newCardOf: .socialHandle)
        #expect(draft.icon == .at)
        draft.setIcon(.bell)
        #expect(draft.config.fields["icon"] == "bell.fill")
        #expect(draft.config.cardIcon == "bell.fill")
        draft.setIcon(nil)
        #expect(!draft.config.resolvedStyle.showsIcon)
        draft.fields["icon"] = "not.a.symbol"
        #expect(draft.config.cardIcon == "at")
    }

    @Test func everyIconExists() {
        for icon in TextCardOptions.Icon.allCases {
            #expect(UIImage(systemName: icon.rawValue) != nil, "\(icon.rawValue)")
        }
    }

    @Test func titleCardsCanRemoveThemselves() {
        var draft = TemplateCardDraft(newCardOf: .titleSubtitle)
        draft.autoRemoveEnabled = true
        #expect(draft.config.autoRemoveAfterSeconds == TemplateCardDraft.defaultAutoRemoveSeconds)
    }

    // MARK: - Mac Cards

    @Test func aMacCardWithTheNewFieldsRoundTrips() throws {
        let json = """
        {"corner":"topTrailing","fields":{"icon":"calendar","smallLine":"above",\
        "subtitle":"Sat 10 AM","title":"Conference"},"template":"titleSubtitle"}
        """
        let config = try #require(OverlayCardConfig.fromSyncJSON(json))
        #expect(config.cardIcon == "calendar")
        #expect(config.standardCardLines.eyebrow == "Sat 10 AM")
        #expect(config.syncJSONString() == json)
    }

    @Test func newFieldsChangeWhatIsDrawn() throws {
        func png(_ kind: OverlayCardTemplateKind, _ extra: [String: String]) throws -> Data {
            var config = OverlayCardTemplate.descriptor(for: kind).sampleConfig
            config.style?.showsIcon = true
            config.fields.merge(extra) { $1 }
            let size = CGSize(width: 960, height: 540)
            return try #require(OverlayCardThumbnail.render(config, in: size)?.pngData())
        }
        let changes: [(OverlayCardTemplateKind, [String: String])] = [
            (.titleSubtitle, ["icon": "star.fill"]),
            (.titleSubtitle, ["smallLine": "above"]),
            (.lowerThirdBanner, ["org": "Northwind"]),
            (.scoreboardSeries, [Key.playerColor(1): "3B82F6"]),
            (.scoreboardVersus, [Key.playerColor(2): "#e5484d"])
        ]
        for (kind, extra) in changes {
            #expect(try png(kind, extra) != png(kind, [:]), "\(kind.rawValue) \(extra)")
        }
        #expect(try png(.scoreboardSeries, [Key.playerColor(1): "blue"]) == png(.scoreboardSeries, [:]))
    }
}
