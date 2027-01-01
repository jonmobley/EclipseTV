//
//  LiveScreenshotTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Testing
import UIKit
@testable import EclipseiPhone

struct LiveScreenshotTests {

    private typealias State = LiveScreenshot.State

    // MARK: Plan

    @Test func plainLiveCardIsDrawnFromThePhonePreview() {
        #expect(LiveScreenshot.plan(for: State()) == .hero)
    }

    @Test func attachedScreenBeatsThePhonePreview() {
        #expect(LiveScreenshot.plan(for: State(isExternalScreenAttached: true)) == .externalScreen)
    }

    @Test func blackoutGivesAPlainPictureWhateverIsUnderIt() {
        let state = State(
            isBlackout: true, isPhoneCameraLive: true, hasLiveVideoFile: true,
            isExternalScreenAttached: true, isHeroPhonePreview: true
        )
        #expect(LiveScreenshot.plan(for: state) == .blankFill)
    }

    @Test func cameraAndVideoUseTheirOwnSourceEvenWithAScreenAttached() {
        #expect(LiveScreenshot.plan(for: State(
            isPhoneCameraLive: true, isExternalScreenAttached: true
        )) == .cameraPhoto)
        #expect(LiveScreenshot.plan(for: State(
            hasLiveVideoFile: true, isExternalScreenAttached: true
        )) == .videoFrame)
    }

    @Test func aBorrowedHeroIsNotTheAudiencePicture() {
        // Lock or Freeze hold with a phone Preview and no screen to read from.
        #expect(LiveScreenshot.plan(for: State(isHeroPhonePreview: true))
            == .unavailable(LiveScreenshot.previewMessage))
        // With a screen attached the screen itself is still the audience picture.
        #expect(LiveScreenshot.plan(for: State(
            isExternalScreenAttached: true, isHeroPhonePreview: true
        )) == .externalScreen)
    }

    @Test func nothingToCaptureWithoutThisShowsLivePreview() {
        #expect(LiveScreenshot.plan(for: State(heroShowsProgram: false, isBlackout: true))
            == .unavailable(LiveScreenshot.nothingLiveMessage))
    }

    @Test func secondPhoneRemoteNeverCaptures() {
        #expect(LiveScreenshot.plan(for: State(isRemoteOperator: true))
            == .unavailable(LiveScreenshot.remoteOperatorMessage))
    }

    // MARK: Pictures

    @Test func pictureSizeKeepsTheShapeWithA1920LongSide() {
        #expect(LiveScreenshot.pixelSize(aspect: 16.0 / 9.0) == CGSize(width: 1920, height: 1080))
        #expect(LiveScreenshot.pixelSize(aspect: 9.0 / 16.0) == CGSize(width: 1080, height: 1920))
        #expect(LiveScreenshot.pixelSize(aspect: 2048.0 / 768.0) == CGSize(width: 1920, height: 720))
        // A broken shape falls back to 16:9.
        #expect(LiveScreenshot.pixelSize(aspect: 0) == CGSize(width: 1920, height: 1080))
    }

    @Test @MainActor func blackoutPictureIsThePlainColourInTheOutputShape() {
        let image = LiveScreenshot.fill(.white, aspect: 16.0 / 9.0)
        #expect(image.size == CGSize(width: 1920, height: 1080))
        #expect(image.scale == 1)
        #expect(VideoPosterFrame.luminance(of: image) > 240)
    }

    @Test func matchesTheMacsWordAndIcon() {
        #expect(LiveScreenshot.title == "Screenshot")
        #expect(LiveScreenshot.systemImage == "camera.viewfinder")
    }

    // MARK: Header

    @Test @MainActor func headerShowsScreenshotOnlyWithLockFreezeAndBlackout() {
        let bar = HomeHeaderBar()
        bar.showsTabStrip = true
        bar.setShowModeChrome(true)
        bar.setTabPage(.show)
        #expect(bar.visibleTrailingControls.liveOutput)
        #expect(bar.isScreenshotButtonVisible)

        bar.setTabPage(.library)
        #expect(!bar.visibleTrailingControls.liveOutput)
        #expect(!bar.isScreenshotButtonVisible)
    }

    @Test @MainActor func headerButtonReportsItsTap() {
        let bar = HomeHeaderBar()
        var taps = 0
        bar.onTakeScreenshot = { taps += 1 }
        // On an iPhone the button is in the row above the preview, not in the bar.
        let button = bar.findButton(identifier: "home.screenshot.button")
            ?? bar.liveControlsRow?.findButton(identifier: "home.screenshot.button")
        button?.sendActions(for: .touchUpInside)
        #expect(taps == 1)
        #expect(button?.accessibilityLabel == "Screenshot")
    }

    @Test @MainActor func iPhoneRowNamesItsButtonsAndFollowsTheBlackoutColour() {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return }
        let bar = HomeHeaderBar()
        func titles() -> [String] {
            let stack = bar.liveControlsRow?.subviews.compactMap { $0 as? UIStackView }.first
            return stack?.arrangedSubviews.compactMap { ($0 as? UIButton)?.configuration?.title } ?? []
        }
        bar.setBlankKind(.black)
        #expect(titles() == ["Screenshot", "Lock", "Freeze", "Black"])
        bar.setBlankKind(.white)
        bar.setBlackLive(true)
        bar.setFrozen(true)
        bar.setLiveLocked(true)
        #expect(titles() == ["Screenshot", "Lock", "Freeze", "White"])
    }

    // MARK: Hero

    @Test @MainActor func heroPictureIsOutputSizedAndPutsTheBadgesBack() {
        // The hero sizes itself by constraints, so it needs a host to get a size.
        let host = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 180))
        let hero = LiveHeaderView()
        host.addSubview(hero)
        NSLayoutConstraint.activate([
            hero.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            hero.topAnchor.constraint(equalTo: host.topAnchor),
            hero.widthAnchor.constraint(equalToConstant: 320),
            hero.heightAnchor.constraint(equalToConstant: 180)
        ])
        host.layoutIfNeeded()
        hero.liveBadge.isHidden = false
        let image = hero.audienceStill()
        #expect(image != nil)
        #expect(abs((image?.size.width ?? 0) * (image?.scale ?? 0) - 1920) < 2)
        #expect(abs((image?.size.height ?? 0) * (image?.scale ?? 0) - 1080) < 2)
        // Whatever was hidden for the picture is back afterwards.
        #expect(!hero.liveBadge.isHidden)
        #expect(hero.layer.cornerRadius > 0)
    }
}

private extension UIView {
    func findButton(identifier: String) -> UIButton? {
        if let button = self as? UIButton, button.accessibilityIdentifier == identifier {
            return button
        }
        for sub in subviews {
            if let found = sub.findButton(identifier: identifier) { return found }
        }
        return nil
    }
}
