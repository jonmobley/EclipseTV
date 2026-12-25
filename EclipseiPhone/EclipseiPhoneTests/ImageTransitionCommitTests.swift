//
//  ImageTransitionCommitTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation
import Testing
import UIKit
@testable import EclipseiPhone

@MainActor
struct ImageTransitionCommitTests {

    private static func makeImage() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
    }

    /// Committing a Crossfade must promote the overlay's decoded still without
    /// clearing the primary.
    @Test func commitAdoptsIncomingStillWithoutSpinner() {
        let vc = PresentationViewController()
        _ = vc.view
        let decoded = Self.makeImage()
        vc.incomingImageView = UIImageView(image: decoded)
        vc.isCommittingTransition = true

        vc.applyShowDirect(.image(URL(fileURLWithPath: "/tmp/eclipse-still-adopt.jpg")))

        #expect(vc.imageView.image === decoded)
        #expect(vc.imageView.isHidden == false)
    }

    /// Outside a commit there is nothing to adopt, so the normal decode path runs.
    @Test func directShowWithoutIncomingStillDecodes() {
        let vc = PresentationViewController()
        _ = vc.view
        let current = Self.makeImage()
        vc.imageView.image = current
        vc.imageView.isHidden = false

        vc.applyShowDirect(.image(URL(fileURLWithPath: "/tmp/eclipse-still-missing.jpg")))

        // The picture on screen stays while the next one decodes.
        #expect(vc.imageView.image === current)
    }

    /// A stale overlay still from an unrelated transition is never adopted.
    @Test func staleIncomingStillIsIgnoredWhenNotCommitting() {
        let vc = PresentationViewController()
        _ = vc.view
        vc.incomingImageView = UIImageView(image: Self.makeImage())
        vc.isCommittingTransition = false

        vc.applyShowDirect(.image(URL(fileURLWithPath: "/tmp/eclipse-still-stale.jpg")))

        // Nothing was visible, so there is nothing to hold.
        #expect(vc.imageView.image == nil)
    }
}
