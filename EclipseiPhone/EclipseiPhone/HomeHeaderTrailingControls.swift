//
//  HomeHeaderTrailingControls.swift
//  EclipseiPhone
//
//  Which buttons sit at the trailing end of the home header. Pure rule, so the
//  page-by-page choice can be tested without building the bar.
//

import Foundation

struct HomeHeaderTrailingControls: Equatable {
    var add = false
    var addMusic = false
    var addLibrary = false
    var newShow = false
    var settings = false
    /// Lock, Freeze and Blackout.
    var liveOutput = false

    /// What the header is showing, as far as the trailing buttons care.
    struct State {
        var isEditingTiles = false
        var showsTabStrip = true
        var tabPage: HomeTab = .home
        /// The whole-app search page is in front (not a page a result filters).
        var isOnSearchPage = false
        var musicAddAvailable = true
        var showsShowChrome = false
        var showsDestinationTabs = false
    }

    static func visible(for state: State) -> HomeHeaderTrailingControls {
        // Arranging / selecting has its own Done and actions; the search page
        // is the whole app, so no page's "+" (or Lock / Freeze / Blackout)
        // belongs on it.
        if state.isEditingTiles { return HomeHeaderTrailingControls() }
        if state.showsTabStrip, state.isOnSearchPage { return HomeHeaderTrailingControls() }

        var controls = HomeHeaderTrailingControls()
        let onLibrary = state.showsTabStrip && state.tabPage == .library
        let onMusic = state.showsTabStrip && state.tabPage == .music
        if onLibrary {
            controls.addLibrary = true
            return controls
        }
        if onMusic {
            controls.addMusic = state.musicAddAvailable
            return controls
        }
        controls.liveOutput = state.showsShowChrome
        // With the text tabs, Settings is in the dropdown, not an icon here.
        controls.settings = !state.showsTabStrip
            && (state.showsShowChrome || state.showsDestinationTabs)
        controls.add = state.showsShowChrome
        controls.newShow = !state.showsShowChrome
        return controls
    }
}
