//
//  TransitionDeadlineTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation
import Testing
import UIKit
@testable import EclipseiPhone

struct TransitionDeadlineTests {

    private let file = URL(fileURLWithPath: "/tmp/eclipse-slow.jpg")
    private let site = URL(string: "https://example.com")!

    @Test func slowPictureKeepsThePreviousOneUp() {
        let still = PresentationSource.image(file).content
        #expect(TransitionDeadline.decide(for: still, waited: 2.5) == .wait)
        #expect(TransitionDeadline.decide(for: still, waited: 20) == .wait)
        #expect(TransitionDeadline.decide(for: still, waited: 30) == .keepPrevious)
    }

    @Test func websiteRevealsOnlyOnceItHasSomethingToShow() {
        let web = PresentationSource.web(site).content
        #expect(TransitionDeadline.decide(for: web, waited: 2.5) == .wait)
        let drawing = TransitionDeadline.Progress(webDidCommit: true, webLoaded: 0.7)
        #expect(TransitionDeadline.decide(for: web, waited: 2.5, progress: drawing) == .reveal)
        #expect(TransitionDeadline.decide(for: web, waited: 30) == .keepPrevious)
    }
}

@MainActor
struct HeldContentTests {

    @Test func leftContentStaysUntilTheNextItemIsCommitted() {
        let vc = PresentationViewController()
        _ = vc.view
        vc.applyShowDirect(.pdf(URL(fileURLWithPath: "/tmp/eclipse-held.pdf")))

        vc.retireAfterHandoff(.pdf)
        #expect(vc.pdfContainer.isHidden == false)

        vc.applyShowDirect(.black)
        #expect(vc.pdfContainer.isHidden)
        #expect(vc.retiredContent.isEmpty)
    }

    @Test func pictureThatCannotLoadLeavesTheCurrentOneUp() {
        let vc = PresentationViewController()
        _ = vc.view
        vc.applyShowDirect(.black)

        vc.show(.image(URL(fileURLWithPath: "/tmp/eclipse-never.jpg")))
        vc.keepPreviousContent(generation: vc.transitionGeneration)

        #expect(vc.presentedSource == .black)
        #expect(vc.isTransitionInFlight == false)
    }
}
