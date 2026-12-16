//
//  PairingCopyTests.swift
//  EclipseAppleTVTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Testing
@testable import EclipseAppleTV

struct PairingCopyTests {

    @Test func theCodeIsSplitInTwoForReading() {
        #expect(PairingCopy.formatted("289975") == "289 975")
    }

    @Test func somethingThatIsNotACodeIsShownAsItIs() {
        #expect(PairingCopy.formatted("------") == "------")
    }

    @Test func theHintShowsOnlyUntilAPhoneHasPaired() {
        #expect(PairingCopy.showsGridHint(hasPairedPhone: false))
        #expect(!PairingCopy.showsGridHint(hasPairedPhone: true))
    }

    @Test func everyPlaceNamesTheIPhonesRealPath() {
        // The iPhone has Settings → EclipseTV → "Connect / Enter Pairing Code…",
        // not a "Connect" button of its own.
        for text in [PairingCopy.steps, PairingCopy.emptyStateBody, PairingCopy.gridHintLead] {
            #expect(text.contains("Settings → EclipseTV"))
        }
    }
}
