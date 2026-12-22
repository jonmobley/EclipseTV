//
//  SingleMainWindowTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Testing
import UIKit
@testable import EclipseiPhone

@MainActor
struct SingleMainWindowTests {

    @Test func firstMainWindowIsAllowed() {
        #expect(!SingleMainWindow.shouldRefuse(newRole: .windowApplication, otherMainWindowCount: 0))
    }

    @Test func secondMainWindowIsRefused() {
        #expect(SingleMainWindow.shouldRefuse(newRole: .windowApplication, otherMainWindowCount: 1))
    }

    /// The TV picture is a scene of its own and must always connect.
    @Test func tvSceneIsNeverRefused() {
        #expect(!SingleMainWindow.shouldRefuse(
            newRole: .windowExternalDisplayNonInteractive, otherMainWindowCount: 1
        ))
    }

    /// No smaller than an upright iPhone, which every layout already handles.
    @Test func minimumSizeIsPhoneSized() {
        #expect(SingleMainWindow.minimumSize.width >= 375)
        #expect(SingleMainWindow.minimumSize.height >= 500)
    }
}
