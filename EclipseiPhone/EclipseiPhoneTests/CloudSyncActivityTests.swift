//
//  CloudSyncActivityTests.swift
//  EclipseiPhoneTests
//

import Testing
@testable import EclipseiPhone

@MainActor
struct CloudSyncActivityTests {

    /// Waits for the icon rather than a set time: CI's test machine can stall the
    /// main actor for minutes.
    private func wait(for activity: CloudSyncActivity, syncing: Bool) async throws {
        for _ in 0..<6000 where activity.isSyncing != syncing {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        #expect(activity.isSyncing == syncing)
    }

    @Test func aQuickCheckNeverShows() {
        let activity = CloudSyncActivity(showDelay: 60, minimumVisible: 0)
        activity.begin(.privateFetch)
        activity.end(.privateFetch)
        #expect(!activity.isSyncing)
    }

    @Test func showsUntilAllOverlappingWorkEnds() async throws {
        let activity = CloudSyncActivity(showDelay: 0, minimumVisible: 0)
        activity.begin(.privateFetch)
        activity.begin(.fileCopy)
        try await wait(for: activity, syncing: true)
        activity.end(.privateFetch)
        #expect(activity.isSyncing)
        activity.end(.fileCopy)
        try await wait(for: activity, syncing: false)
    }

    @Test func staysForItsMinimumTime() async throws {
        let activity = CloudSyncActivity(showDelay: 0, minimumVisible: 3600)
        activity.begin(.download)
        try await wait(for: activity, syncing: true)
        activity.end(.download)
        try await Task.sleep(nanoseconds: 100_000_000)
        #expect(activity.isSyncing)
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
