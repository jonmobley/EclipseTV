//
//  LibraryGridViewController+RibbonShape.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Ribbon tile shape

extension LibraryGridViewController {
    /// Display Mode whose tile shape the live ribbon uses.
    ///
    /// Poll cues (Join, Question, Results) are words, not pictures of the
    /// screen, so they keep the Landscape 16:9 tile even in a Vertical show,
    /// like the Mac's poll and Q&A ribbons. Slides and camera frames keep the
    /// show's own shape.
    var ribbonThumbOrientation: ExternalOutputOrientation {
        Self.ribbonThumbOrientation(
            showsPollCues: showsLivePollRibbon,
            displayMode: ExternalOutputSettings.orientation
        )
    }

    /// Display Mode whose tile shape a ribbon uses.
    /// - Parameters:
    ///   - showsPollCues: Whether the ribbon holds poll cues.
    ///   - displayMode: The show's Display Mode.
    /// - Returns: Landscape for poll cues, else `displayMode`.
    static func ribbonThumbOrientation(
        showsPollCues: Bool,
        displayMode: ExternalOutputOrientation
    ) -> ExternalOutputOrientation {
        showsPollCues ? .landscape : displayMode
    }
}
