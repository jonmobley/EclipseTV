//
//  SlideDesignerModel.swift
//  EclipseiPhone
//
//  Description: The slide being designed: the design itself, which element
//               is selected, and the steps that can be undone.
//  Thread Safety: Main thread only - observable model read by SwiftUI.
//

import UIKit
import Combine
import SwiftUI

// MARK: - SlideDesignerModel

/// Holds one designer window's slide and applies every change to it.
///
/// Thread Safety: Main actor only.
@MainActor
final class SlideDesignerModel: ObservableObject {

    // MARK: - Constants

    /// Most undo steps kept.
    static let historyLimit = 100
    /// How far a new or copied element lands from the one before it.
    static let stagger = 0.03
    /// One press of an arrow key, as a fraction of the slide.
    static let nudge = 0.005

    // MARK: - Properties

    @Published var design: SlideDesign
    @Published var selectedID: UUID? {
        didSet { lastReason = nil }
    }
    @Published private(set) var canUndo = false

    /// The card being edited, or nil for a new slide.
    let editingItemID: String?

    private var history: [SlideDesign] = []
    private var lastReason: String?

    // MARK: - Initialization

    /// - Parameters:
    ///   - design: The design the window opens on.
    ///   - editingItemID: The card being edited, or nil for a new slide.
    init(design: SlideDesign, editingItemID: String? = nil) {
        self.design = design
        self.editingItemID = editingItemID
    }

    // MARK: - Selection

    /// The selected element, if any.
    var selected: SlideElement? {
        design.index(of: selectedID).map { design.elements[$0] }
    }

    // MARK: - Undo

    /// Remembers the design as it is now, before a change.
    /// - Parameter reason: Changes with the same reason in a row (a slider
    ///   being dragged) are remembered once; nil always remembers.
    func checkpoint(_ reason: String? = nil) {
        if let reason, reason == lastReason { return }
        lastReason = reason
        history.append(design)
        if history.count > Self.historyLimit { history.removeFirst() }
        canUndo = true
    }

    /// Ends a run of same-reason changes, so the next one is remembered.
    func endRun() {
        lastReason = nil
    }

    /// Puts back the design as it was before the last change.
    func undo() {
        guard let previous = history.popLast() else { return }
        design = previous
        if design.index(of: selectedID) == nil { selectedID = nil }
        lastReason = nil
        canUndo = !history.isEmpty
    }

    // MARK: - Elements

    /// Adds an element on top and selects it.
    /// - Parameter element: The new element.
    func add(_ element: SlideElement) {
        guard design.hasRoom else { return }
        checkpoint()
        var element = element
        let taken = design.elements.filter { abs($0.centerX - element.centerX) < 0.001 && abs($0.centerY - element.centerY) < 0.001 }.count
        element.centerX += Double(taken) * Self.stagger
        element.centerY += Double(taken) * Self.stagger
        element.clamp()
        design.elements.append(element)
        selectedID = element.id
    }

    /// Changes one element without remembering an undo step.
    /// - Parameters:
    ///   - id: The element.
    ///   - change: What to change.
    func update(_ id: UUID, _ change: (inout SlideElement) -> Void) {
        guard let index = design.index(of: id) else { return }
        change(&design.elements[index])
        design.elements[index].clamp()
        if design.elements[index].isRound {
            design.elements[index].makeSquare(slideAspect: design.slideAspect)
        }
    }

    /// A two-way link to one value of the selected element, for the side panel.
    /// - Parameters:
    ///   - keyPath: The value.
    ///   - fallback: What to show while nothing is selected.
    func binding<Value>(_ keyPath: WritableKeyPath<SlideElement, Value>, fallback: Value) -> Binding<Value> {
        Binding(
            get: { [weak self] in self?.selected?[keyPath: keyPath] ?? fallback },
            set: { [weak self] value in
                guard let self, let id = self.selectedID else { return }
                self.checkpoint("\(id)-\(keyPath)")
                self.update(id) { $0[keyPath: keyPath] = value }
            }
        )
    }

    /// Removes the selected element.
    func deleteSelected() {
        guard let index = design.index(of: selectedID) else { return }
        checkpoint()
        design.elements.remove(at: index)
        selectedID = nil
    }

    /// Adds a copy of the selected element, a little down and right.
    func duplicateSelected() {
        guard var copy = selected, design.hasRoom else { return }
        checkpoint()
        copy.id = UUID()
        copy.centerX += Self.stagger
        copy.centerY += Self.stagger
        copy.clamp()
        design.elements.append(copy)
        selectedID = copy.id
    }

    /// Moves the selected element one step to the front (+1) or back (-1).
    func shiftSelected(by step: Int) {
        guard let id = selectedID else { return }
        checkpoint()
        design.shift(id, by: step)
    }

    /// Stretches the selected picture over the whole slide, behind everything.
    func useSelectedAsBackground() {
        guard let id = selectedID, let index = design.index(of: id) else { return }
        checkpoint()
        var element = design.elements.remove(at: index)
        element.coverSlide()
        design.elements.insert(element, at: 0)
    }

    /// Moves the selected element a small step.
    /// - Parameters:
    ///   - dx: Steps right (negative for left).
    ///   - dy: Steps down (negative for up).
    func nudgeSelected(dx: Double, dy: Double) {
        guard let id = selectedID else { return }
        checkpoint("nudge-\(id)")
        update(id) {
            $0.centerX += dx * Self.nudge
            $0.centerY += dy * Self.nudge
        }
    }

    /// Changes the background colours.
    /// - Parameter blend: The new colours.
    func setBlend(_ blend: TitleSlideBlend) {
        guard blend.startHex != design.startHex || blend.endHex != design.endHex
                || design.background != .blend else { return }
        checkpoint("blend")
        design.blend = blend
        design.backgroundKind = nil
    }
}
