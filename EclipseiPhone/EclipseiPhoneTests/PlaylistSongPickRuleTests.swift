//
//  PlaylistSongPickRuleTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Testing
@testable import EclipseiPhone

struct PlaylistSongPickRuleTests {

    @Test func aSongNotInThePlaylistIsAdded() {
        #expect(PlaylistSongPickRule.change(
            isMember: false, playlistIsProtected: false, trackIsProtected: false
        ) == .add)
        #expect(PlaylistSongPickRule.change(
            isMember: false, playlistIsProtected: true, trackIsProtected: true
        ) == .add)
    }

    @Test func aSongInThePlaylistIsTakenOut() {
        #expect(PlaylistSongPickRule.change(
            isMember: true, playlistIsProtected: false, trackIsProtected: true
        ) == .remove)
        #expect(PlaylistSongPickRule.change(
            isMember: true, playlistIsProtected: true, trackIsProtected: false
        ) == .remove)
    }

    @Test func aBuiltInSongStaysInItsBuiltInPlaylist() {
        #expect(PlaylistSongPickRule.change(
            isMember: true, playlistIsProtected: true, trackIsProtected: true
        ) == .none)
    }
}
