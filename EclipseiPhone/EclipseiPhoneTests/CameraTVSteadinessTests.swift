//
//  CameraTVSteadinessTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation
import Testing
import UIKit
@testable import EclipseiPhone

/// The TV must not blink when a photo is taken or the camera screen closes.
@MainActor
struct CameraTVSteadinessTests {

    @Test func liveCameraIsNotRebuiltWhenAskedForAgain() {
        let vc = PresentationViewController()
        _ = vc.view
        let camera = PresentationSource.camera
        #expect(vc.shouldSkipCameraReshow(camera) == false)
        vc.applyShowDirect(camera)
        let generation = vc.transitionGeneration
        vc.show(camera)
        vc.showIfNeeded(camera)
        #expect(vc.transitionGeneration == generation)
        #expect(vc.isTransitionInFlight == false)
    }

    @Test func cameraComesBackAfterSomethingElse() {
        let vc = PresentationViewController()
        _ = vc.view
        vc.applyShowDirect(.camera)
        vc.applyShowDirect(.black)
        #expect(vc.shouldSkipCameraReshow(.camera) == false)
    }

    @Test func blackAlreadyUpIsNotRebuilt() {
        let vc = PresentationViewController()
        _ = vc.view
        vc.applyShowDirect(.black)
        let generation = vc.transitionGeneration
        vc.showIfNeeded(.black)
        #expect(vc.transitionGeneration == generation)
    }

    @Test func recordingSetupIsTouchedOnlyWhenSomethingIsMissing() {
        func needs(_ output: Bool, _ mic: Bool, _ allowed: Bool) -> Bool {
            CameraManager.needsRecordingReconfiguration(
                hasMovieOutput: output, hasMicrophone: mic, microphoneAllowed: allowed
            )
        }
        #expect(needs(false, false, false))
        #expect(needs(true, false, true))
        #expect(needs(true, true, true) == false)
        #expect(needs(true, false, false) == false)
    }
}
