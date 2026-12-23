//
//  TemplateCardDraft.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//
//  Description: Editable state behind the template field editor: fields,
//               look, position, layout options and auto-remove, turned into an
//               `OverlayCardConfig` the same way the Mac editor does.
//  Thread Safety: Value type - no shared mutable state.
//

import Foundation

// MARK: - TemplateCardPosition

/// Where the editor puts the card: a corner dock, centered, or a placement
/// the Mac set by dragging (kept as is until the operator picks another).
enum TemplateCardPosition: Hashable {
    case corner(OverlayCorner)
    case center
    case custom

    /// User-facing label for the position picker.
    var label: String {
        switch self {
        case .corner(let corner): return corner.label
        case .center: return "Center"
        case .custom: return "Custom"
        }
    }
}

// MARK: - TemplateCardDraft

/// The editor's working copy of a card.
struct TemplateCardDraft: Equatable {

    // MARK: - Constants

    /// Auto-remove defaults (same as the Mac).
    static let defaultAutoRemoveSeconds = 15
    static let autoRemoveRange = 3...300

    // MARK: - Properties

    /// The kind the draft began as; ``template`` is what it saves as.
    let startingKind: OverlayCardTemplate.Kind
    var name: String
    var fields: [String: String]
    var corner: OverlayCorner
    var placement: OverlayCardPlacement?
    var style: OverlayCardStyle
    /// Name cards only: whether the role sits on a band in the accent color.
    var roleOnBand: Bool
    /// What a two-team board shows; ignored by every other card.
    private(set) var boardOptions: TwoTeamBoardOptions
    var autoRemoveEnabled: Bool
    var autoRemoveSeconds: Int
    /// Carried through untouched so a Mac AI-made card keeps its flag.
    let madeByAI: Bool?

    // MARK: - Initialization

    /// A fresh draft for `kind` with empty fields and the template's defaults.
    init(newCardOf kind: OverlayCardTemplateKind) {
        let descriptor = OverlayCardTemplate.editorDescriptor(for: kind)
        startingKind = kind
        name = descriptor.displayName
        fields = Dictionary(uniqueKeysWithValues: descriptor.fields.map { ($0.key, "") })
        corner = kind.preferredCorner
        placement = OverlayCardTemplate.defaultPlacement(for: kind)
        style = descriptor.defaultStyle
        roleOnBand = kind == .lowerThirdBanner
        boardOptions = TwoTeamBoardOptions(kind: kind, fields: [:])
        autoRemoveEnabled = false
        autoRemoveSeconds = Self.defaultAutoRemoveSeconds
        madeByAI = nil
    }

    /// A draft seeded from an existing card.
    init(editing card: ShowTemplateCard) {
        let config = card.config
        startingKind = config.template
        name = card.name
        fields = config.fields
        corner = config.corner
        placement = config.placement
        style = config.resolvedStyle
        roleOnBand = config.template == .lowerThirdBanner
        boardOptions = TwoTeamBoardOptions(kind: config.template, fields: config.fields)
        autoRemoveEnabled = config.autoRemoveAfterSeconds != nil
        autoRemoveSeconds = config.autoRemoveAfterSeconds ?? Self.defaultAutoRemoveSeconds
        madeByAI = config.madeByAI
    }

    // MARK: - Derived

    /// The kind the draft saves as: name cards and two-team boards follow
    /// their options, everything else keeps its kind.
    var template: OverlayCardTemplate.Kind {
        if startingKind.isNameCard { return roleOnBand ? .lowerThirdBanner : .lowerThirdSpeaker }
        if startingKind.isTwoTeamBoard { return boardOptions.kind }
        return startingKind
    }

    /// The gallery template this editor belongs to (its name and icon).
    var descriptor: OverlayCardTemplate {
        OverlayCardTemplate.editorDescriptor(for: startingKind)
    }

    /// The text rows to show. A board's period and clock are left out: they
    /// sit under their own switches.
    var textFields: [OverlayCardField] {
        guard startingKind.isTwoTeamBoard else { return descriptor.fields }
        typealias Key = OverlayCardTemplate.ScoreboardKey
        return OverlayCardTemplate.descriptor(for: template).fields.filter {
            $0.key != Key.period && $0.key != Key.clock
        }
    }

    /// Whether this template offers "remove after".
    var supportsAutoRemove: Bool { template.supportsAutoRemove }

    /// Add / Save is enabled once the first field has text (Mac rule).
    var canCommit: Bool {
        guard let key = descriptor.fields.first?.key else { return true }
        return !(fields[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The config to save.
    var config: OverlayCardConfig {
        OverlayCardConfig(
            template: template,
            fields: startingKind.isTwoTeamBoard ? boardOptions.normalized(fields) : fields,
            corner: corner,
            style: style,
            placement: placement,
            autoRemoveAfterSeconds: supportsAutoRemove && autoRemoveEnabled
                ? min(Self.autoRemoveRange.upperBound,
                      max(Self.autoRemoveRange.lowerBound, autoRemoveSeconds))
                : nil,
            madeByAI: madeByAI
        )
    }

    /// The look whose palette the style currently matches, if any.
    var look: OverlayCardLook? { OverlayCardLook.matching(style) }

    // MARK: - Layout Options

    /// Changes what a two-team board shows, filling in starting text for a
    /// part that was just switched on.
    mutating func setBoardOptions(_ options: TwoTeamBoardOptions) {
        fields = options.preparing(fields, from: boardOptions)
        boardOptions = options
    }

    /// The icon beside a text card's words, or nil when it shows none.
    var icon: TextCardOptions.Icon? {
        guard style.showsIcon else { return nil }
        return TextCardOptions.icon(config) ?? TextCardOptions.Icon(rawValue: descriptor.cardIcon)
    }

    /// Picks the icon; nil hides it.
    mutating func setIcon(_ icon: TextCardOptions.Icon?) {
        style.showsIcon = icon != nil
        if let icon { fields[TextCardOptions.iconKey] = icon.rawValue }
    }

    /// Whether a text card's small line sits above the big one.
    var smallLineAbove: Bool {
        get { TextCardOptions.smallLineIsAbove(config) }
        set { fields[TextCardOptions.smallLineKey] = newValue ? TextCardOptions.above : nil }
    }

    // MARK: - Position

    /// Positions the picker offers (Custom only while a dragged placement is kept).
    var positionChoices: [TemplateCardPosition] {
        var choices = OverlayCorner.allCases.map { TemplateCardPosition.corner($0) }
        choices.insert(.center, at: 0)
        if position == .custom { choices.append(.custom) }
        return choices
    }

    /// The current position.
    var position: TemplateCardPosition {
        guard let placement else { return .corner(corner) }
        let clamped = placement.clamped()
        return clamped.centerX == 0.5 && clamped.centerY == 0.5 ? .center : .custom
    }

    /// Applies a position choice; corners dock (placement cleared).
    mutating func setPosition(_ choice: TemplateCardPosition) {
        switch choice {
        case .corner(let newCorner):
            corner = newCorner
            placement = nil
        case .center:
            placement = OverlayCardPlacement(centerX: 0.5, centerY: 0.5, scale: placement?.scale ?? 1)
        case .custom:
            break
        }
    }

    /// Applies a shared look, keeping the template's own sizes and layout.
    mutating func applyLook(_ look: OverlayCardLook) {
        style = look.apply(to: style)
    }
}

// MARK: - Kind Alias

extension OverlayCardTemplate {
    /// Shorthand used by the editor.
    typealias Kind = OverlayCardTemplateKind
}
