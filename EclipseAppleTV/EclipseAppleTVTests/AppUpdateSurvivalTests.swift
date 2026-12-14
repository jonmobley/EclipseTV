//
//  AppUpdateSurvivalTests.swift
//  EclipseAppleTVTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//
//  An app update moves the app's own folder (and often its data folder). Anything
//  saved as a full path has to survive that: the built-in sample video stays in the
//  library, and per-video Loop / Mute choices stay with their video.
//

import Testing
import Foundation
@testable import EclipseAppleTV

@MainActor
struct AppUpdateSurvivalTests {

    private func makeDefaults() -> (UserDefaults, () -> Void) {
        let suite = "AppUpdateSurvivalTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        return (defaults, { defaults.removePersistentDomain(forName: suite) })
    }

    /// A real file standing in for "the video inside the current install".
    private func makeBundledFile(named name: String) -> String {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("NewInstall.\(UUID().uuidString)/Eclipse.app", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        try? Data([0x00]).write(to: url)
        return url.path
    }

    @Test func shippedVideoIsFoundAgainAfterTheAppMoves() {
        let (defaults, cleanup) = makeDefaults()
        defer { cleanup() }
        let current = makeBundledFile(named: "video1.mp4")
        defer { try? FileManager.default.removeItem(atPath: current) }
        let stale = "/old/Bundle/Application/AAAA/EclipseAppleTV.app/video1.mp4"
        defaults.set([stale], forKey: "EclipseTV.recentImagesKey.landscape")

        let sut = MediaDataSource(defaults: defaults,
                                  bundledPath: { $0 == "video1.mp4" ? current : nil })

        #expect(sut.count == 1)
        #expect(sut.getPath(at: 0) == current)
        #expect(sut.ledger(for: .landscape).items.isEmpty)
    }

    @Test func shippedVideoTheAppNoLongerShipsIsDroppedNotListedAsMissing() {
        let (defaults, cleanup) = makeDefaults()
        defer { cleanup() }
        let stale = "/old/Bundle/Application/AAAA/EclipseAppleTV.app/retired.mp4"
        defaults.set([stale], forKey: "EclipseTV.recentImagesKey.landscape")

        let sut = MediaDataSource(defaults: defaults, bundledPath: { _ in nil })

        #expect(sut.isEmpty)
        #expect(sut.ledger(for: .landscape).items.isEmpty)
    }

    @Test func aPhonesPurgedFileIsStillListedAsMissing() {
        let (defaults, cleanup) = makeDefaults()
        defer { cleanup() }
        let purged = "/old/Data/Application/BBBB/Library/Caches/Media/Landscape/1F2E.jpg"
        defaults.set([purged], forKey: "EclipseTV.recentImagesKey.landscape")

        let sut = MediaDataSource(defaults: defaults, bundledPath: { _ in nil })

        #expect(sut.isEmpty)
        #expect(sut.ledger(for: .landscape).items.map(\.id) == ["1F2E.jpg"])
    }

    @Test func missingEntryLeftByAnOlderBuildForAShippedVideoIsCleared() throws {
        let (defaults, cleanup) = makeDefaults()
        defer { cleanup() }
        let entries = [
            UnavailableItem(id: "video1.mp4", name: "video1.mp4", isVideo: true, lastIndex: 3),
            UnavailableItem(id: "1F2E.jpg", name: "1F2E.jpg", isVideo: false, lastIndex: 0)
        ]
        defaults.set(try JSONEncoder().encode(entries),
                     forKey: "EclipseTV.unavailableLedger.landscape")

        let sut = MediaDataSource(defaults: defaults,
                                  bundledPath: { $0 == "video1.mp4" ? "/now/Eclipse.app/video1.mp4" : nil })

        #expect(sut.ledger(for: .landscape).items.map(\.id) == ["1F2E.jpg"])
    }

    @Test func videoSettingsFollowTheFileWhenItsFolderMoves() {
        let (defaults, cleanup) = makeDefaults()
        defer { cleanup() }
        let before = "/Data/Application/OLD/Library/Caches/Media/Landscape/clip.mp4"
        let after = "/Data/Application/NEW/Library/Caches/Media/Landscape/clip.mp4"

        AppState(defaults: defaults).updateVideoSetting(for: before, keyPath: \.isMuted, value: true)

        #expect(AppState(defaults: defaults).getVideoSettings(for: after).isMuted)
    }

    @Test func videoSettingsSavedByOlderBuildsUnderFullPathsAreKept() throws {
        let (defaults, cleanup) = makeDefaults()
        defer { cleanup() }
        var saved = AppState.VideoSettings()
        saved.isLooping = true
        let old = ["/Data/Application/OLD/Library/Caches/Media/Landscape/clip.mp4": saved]
        defaults.set(try JSONEncoder().encode(old), forKey: "EclipseTV.VideoSettings")

        let settings = AppState(defaults: defaults)
            .getVideoSettings(for: "/Data/Application/NEW/Library/Caches/Media/Landscape/clip.mp4")

        #expect(settings.isLooping)
    }
}
