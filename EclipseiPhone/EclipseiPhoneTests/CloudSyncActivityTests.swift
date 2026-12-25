//
//  CloudSyncActivityTests.swift
//  EclipseiPhoneTests
//

import Testing
@testable import EclipseiPhone

@MainActor
struct CloudSyncActivityTests {

    private func pause(_ seconds: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    @Test func aQuickCheckNeverShows() async throws {
        let activity = CloudSyncActivity(showDelay: 0.3, minimumVisible: 0)
        activity.begin(.privateFetch)
        activity.end(.privateFetch)
        try await pause(0.6)
        #expect(!activity.isSyncing)
    }

    @Test func showsUntilAllOverlappingWorkEnds() async throws {
        let activity = CloudSyncActivity(showDelay: 0.05, minimumVisible: 0)
        activity.begin(.privateFetch)
        activity.begin(.fileCopy)
        try await pause(0.4)
        #expect(activity.isSyncing)
        activity.end(.privateFetch)
        try await pause(0.2)
        #expect(activity.isSyncing)
        activity.end(.fileCopy)
        try await pause(0.3)
        #expect(!activity.isSyncing)
    }

    @Test func staysForItsMinimumTime() async throws {
        let activity = CloudSyncActivity(showDelay: 0, minimumVisible: 1.5)
        activity.begin(.download)
        try await pause(0.3)
        activity.end(.download)
        try await pause(0.3)
        #expect(activity.isSyncing)
        try await pause(1.5)
        #expect(!activity.isSyncing)
    }

    @Test func spinnerShowsOnlyOnAShowPage() {
        let header = HomeHeaderBar()
        header.setSyncingFromCloud(true)
        #expect(!header.isSyncSpinnerVisible)
        header.setShowModeChrome(true)
        #expect(header.isSyncSpinnerVisible)
        header.setArranging(true)
        #expect(!header.isSyncSpinnerVisible)
        header.setArranging(false)
        header.setSyncingFromCloud(false)
        #expect(!header.isSyncSpinnerVisible)
    }
}
