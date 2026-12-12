//
//  ScrubPreviewTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Testing
import UIKit
@testable import EclipseiPhone

@MainActor
struct ScrubPreviewTests {

    // MARK: - Layout

    @Test func pictureIsSixteenByNineUntilTheVideoShapeIsKnown() {
        let size = ScrubPreviewLayout.pictureSize(aspect: nil)
        #expect(size.width == ScrubPreviewLayout.maxSide)
        #expect(abs(size.width / size.height - 16.0 / 9.0) < 0.02)
    }

    @Test func pictureTakesTheVideoShape() {
        let vertical = ScrubPreviewLayout.pictureSize(aspect: 9.0 / 16.0)
        #expect(vertical.height == ScrubPreviewLayout.maxSide)
        #expect(vertical.width < vertical.height)

        let banner = ScrubPreviewLayout.pictureSize(aspect: 10)
        #expect(banner.height == ScrubPreviewLayout.minSide)

        let broken = ScrubPreviewLayout.pictureSize(aspect: 0)
        #expect(broken == ScrubPreviewLayout.pictureSize(aspect: nil))
    }

    @Test func bubbleSitsCentredAboveTheKnob() {
        let container = CGRect(x: 0, y: 0, width: 400, height: 800)
        let knob = CGRect(x: 190, y: 500, width: 20, height: 20)
        let size = CGSize(width: 160, height: 90)
        let frame = ScrubPreviewLayout.frame(size: size, knob: knob, container: container)
        #expect(frame.midX == knob.midX)
        #expect(frame.maxY == knob.minY - ScrubPreviewLayout.gap)
        #expect(frame.size == size)
    }

    @Test func bubbleStaysOnScreenAtBothEnds() {
        let container = CGRect(x: 0, y: 0, width: 400, height: 800)
        let size = CGSize(width: 160, height: 90)
        let left = ScrubPreviewLayout.frame(
            size: size, knob: CGRect(x: 0, y: 500, width: 20, height: 20), container: container
        )
        #expect(left.minX == ScrubPreviewLayout.margin)
        let right = ScrubPreviewLayout.frame(
            size: size, knob: CGRect(x: 380, y: 500, width: 20, height: 20), container: container
        )
        #expect(right.maxX == container.maxX - ScrubPreviewLayout.margin)
        let top = ScrubPreviewLayout.frame(
            size: size, knob: CGRect(x: 190, y: 20, width: 20, height: 20), container: container
        )
        #expect(top.minY == ScrubPreviewLayout.margin)
    }

    // MARK: - Transport

    private func makeControls(url: URL?) -> (UIWindow, PlaybackControlsView, UISlider) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let controls = PlaybackControlsView(style: .bar)
        controls.frame = CGRect(x: 0, y: 500, width: 400, height: PlaybackControlsView.barHeight)
        window.addSubview(controls)
        window.isHidden = false
        controls.layoutIfNeeded()
        controls.scrubPreviewURL = url
        controls.update(isPlaying: false, currentTime: 5, duration: 60)
        let slider = Self.slider(in: controls)!
        return (window, controls, slider)
    }

    private static func slider(in view: UIView) -> UISlider? {
        if let slider = view as? UISlider { return slider }
        for sub in view.subviews {
            if let found = slider(in: sub) { return found }
        }
        return nil
    }

    @Test func draggingShowsThePreviewAboveTheBarForAFileOnThePhone() throws {
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("none.mov")
        let (window, controls, slider) = makeControls(url: url)
        #expect(controls.scrubBubble == nil)

        slider.sendActions(for: .touchDown)
        let bubble = try #require(controls.scrubBubble)
        #expect(bubble.superview === window)
        #expect(bubble.frame.maxY <= controls.frame.minY + PlaybackControlsView.barHeight / 2)
        #expect(bubble.timeText == "0:05")

        slider.value = 42
        slider.sendActions(for: .valueChanged)
        #expect(bubble.timeText == "0:42")

        slider.sendActions(for: .touchUpInside)
        #expect(controls.scrubBubble == nil)
    }

    @Test func noPreviewWithoutAFile() {
        let (_, controls, slider) = makeControls(url: nil)
        slider.sendActions(for: .touchDown)
        #expect(controls.scrubBubble == nil)
        slider.sendActions(for: .touchUpInside)
    }

    @Test func changingTheVideoMidDragTakesThePreviewDown() {
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("none.mov")
        let (_, controls, slider) = makeControls(url: url)
        slider.sendActions(for: .touchDown)
        #expect(controls.scrubBubble != nil)
        controls.scrubPreviewURL = nil
        #expect(controls.scrubBubble == nil)
        slider.sendActions(for: .touchUpInside)
    }
}
