//
//  GridCameraRibbonTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation
import UIKit
import Testing
@testable import EclipseiPhone

/// The ribbon under the live camera hero: frames, then Background, then quick changes.
struct GridCameraRibbonTests {

    @Test func framesThenBackgroundThenQuickChanges() {
        let frame = UUID(), still = UUID()
        #expect(GridCameraRibbonItem.items(
            frameIds: [frame], hasBackground: true, cutawayIds: [still]
        ) == [.frame(frame), .background, .cutaway(still)])
    }

    @Test func noBackgroundTileWithoutABackground() {
        let still = UUID()
        #expect(GridCameraRibbonItem.items(
            frameIds: [], hasBackground: false, cutawayIds: [still]
        ) == [.cutaway(still)])
    }

    /// VoiceOver hears which frame is on; stills carry no On / Off.
    @Test func framesSpeakOnOrOff() {
        let on = UUID(), off = UUID()
        #expect(GridCameraRibbonItem.frame(on).spokenState(selectedFrameId: on) == "On")
        #expect(GridCameraRibbonItem.frame(off).spokenState(selectedFrameId: on) == "Off")
        #expect(GridCameraRibbonItem.frame(off).spokenState(selectedFrameId: nil) == "Off")
        #expect(GridCameraRibbonItem.background.spokenState(selectedFrameId: on) == nil)
        #expect(GridCameraRibbonItem.cutaway(on).spokenState(selectedFrameId: on) == nil)
    }

    /// A ribbon tile recycled as an ordinary Show tile stops saying On / Off.
    @MainActor @Test func reusedTileDropsOnOff() {
        let cell = LibraryThumbnailCell(frame: CGRect(x: 0, y: 0, width: 160, height: 90))
        cell.accessibilityValue = "On"
        cell.prepareForReuse()
        #expect(cell.accessibilityValue == nil)
    }

    @Test func emptyWhenNothingToShow() {
        #expect(GridCameraRibbonItem.items(
            frameIds: [], hasBackground: false, cutawayIds: []
        ).isEmpty)
    }
}

/// Recording time shown over the live camera (Show hero and full-screen camera).
struct CameraRecordingClockTests {

    @Test func clockText() {
        #expect(CameraManager.recordingClockText(elapsed: 0) == "0:00")
        #expect(CameraManager.recordingClockText(elapsed: 7.9) == "0:07")
        #expect(CameraManager.recordingClockText(elapsed: 754) == "12:34")
        #expect(CameraManager.recordingClockText(elapsed: 3723) == "1:02:03")
        #expect(CameraManager.recordingClockText(elapsed: -5) == "0:00")
    }

    /// The pill sits top centre of the hero while recording and leaves with it.
    @MainActor @Test func heroShowsRecordingTimeTopCentre() throws {
        let hero = LiveHeaderView(frame: CGRect(x: 0, y: 0, width: 360, height: 202))
        hero.setCameraCaptureVisible(true, isRecording: false)
        #expect(hero.cameraRecordingPill == nil)

        let start = Date().addingTimeInterval(-65)
        hero.setCameraRecordingTime(since: start)
        hero.layoutIfNeeded()
        let pill = try #require(hero.cameraRecordingPill)
        // A busy machine can take seconds to get here, so any time from the start
        // of this test to now is an honest reading (GitHub once showed "1:06").
        let newest = max(65, Int(Date().timeIntervalSince(start)))
        let honest = (65...newest).map { CameraManager.recordingClockText(elapsed: TimeInterval($0)) }
        #expect(honest.contains(hero.cameraRecordingLabel?.text ?? ""))
        #expect(abs(pill.center.x - hero.bounds.midX) < 1)
        #expect(pill.frame.minY < 20)

        hero.setCameraCaptureVisible(false)
        #expect(hero.cameraRecordingPill == nil)
        #expect(hero.cameraRecordingTick == nil)
    }
}

/// The Pictures sheet is the one place for frames (the Camera Frames sheet is gone).
struct CameraPicturesSheetMergeTests {

    /// A frame that is on wears the blue ON badge; the tile outline stays grey.
    @MainActor @Test func onBadgeIsBlue() {
        #expect(CameraFrameOnBadge().backgroundColor == .liveStroke)
        #expect(CameraFrameRibbonCell.showsLiveOutline(isOn: true, isFrame: true) == false)
    }

    /// A frame hidden from the camera screen stays in the sheet, dimmed.
    @MainActor @Test func hiddenFrameIsDimmedAndResetOnReuse() {
        let cell = CameraFrameRibbonCell(frame: CGRect(x: 0, y: 0, width: 110, height: 62))
        cell.configure(image: nil, isOn: false, isFrame: true)
        cell.setHiddenFromCamera(true)
        #expect(cell.accessibilityValue == "Hidden from camera")
        cell.prepareForReuse()
        cell.configure(image: nil, isOn: false, isFrame: true)
        #expect(cell.accessibilityValue == "Off")
    }
}
