//
//  HomeHeaderTrailingControlsTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Testing
import UIKit
@testable import EclipseiPhone

struct HomeHeaderTrailingControlsTests {

    private typealias Controls = HomeHeaderTrailingControls

    @Test func searchPageShowsNoTrailingControlsFromAnyPage() {
        for page in HomeTab.allCases {
            for showOpen in [false, true] {
                let visible = Controls.visible(for: .init(
                    tabPage: page, isOnSearchPage: true, showsShowChrome: showOpen
                ))
                #expect(visible == Controls(), "from \(page), show open: \(showOpen)")
            }
        }
    }

    @Test func eachPageKeepsItsOwnControls() {
        #expect(Controls.visible(for: .init(tabPage: .library))
            == Controls(addLibrary: true))
        #expect(Controls.visible(for: .init(tabPage: .music))
            == Controls(addMusic: true))
        #expect(Controls.visible(for: .init(tabPage: .music, musicAddAvailable: false))
            == Controls())
        #expect(Controls.visible(for: .init(tabPage: .home))
            == Controls(newShow: true))
        #expect(Controls.visible(for: .init(tabPage: .show, showsShowChrome: true))
            == Controls(add: true, liveOutput: true))
    }

    @Test func resultFilteringOnARealPageKeepsThatPagesControls() {
        // A tapped result filters its page; the search page is not in front.
        #expect(Controls.visible(for: .init(tabPage: .music, isOnSearchPage: false))
            == Controls(addMusic: true))
    }

    @Test func editingTilesHidesEverything() {
        #expect(Controls.visible(for: .init(
            isEditingTiles: true, tabPage: .show, showsShowChrome: true
        )) == Controls())
    }

    @Test @MainActor func headerBarHidesPlusOnSearchPageAndRestoresIt() {
        let bar = HomeHeaderBar()
        bar.showsTabStrip = true
        bar.setShowModeChrome(true)
        bar.setTabPage(.show)
        #expect(bar.visibleTrailingControls.add)
        #expect(bar.visibleTrailingControls.liveOutput)

        bar.setSearchPageInFront(true)
        #expect(bar.visibleTrailingControls == Controls())

        bar.setSearchPageInFront(false)
        #expect(bar.visibleTrailingControls.add)

        bar.setTabPage(.music)
        bar.setSearchPageInFront(true)
        #expect(!bar.visibleTrailingControls.addMusic)
    }
}
