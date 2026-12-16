//
//  WebsiteComposeTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation
import Testing
@testable import EclipseiPhone

struct WebsiteComposeTests {

    @Test func keyboardCheckOnURLMovesToTitle() {
        #expect(
            AddWebsiteViewController.keyboardReturnAction(isURLField: true) == .focusTitle
        )
    }

    @Test func keyboardCheckOnTitleHidesKeyboardInsteadOfAdding() {
        #expect(
            AddWebsiteViewController.keyboardReturnAction(isURLField: false) == .hideKeyboard
        )
    }

    @Test func showGridFindsAddedWebsiteCard() {
        let page = WebPage(
            title: "Example",
            url: URL(string: "https://example.com")!
        )
        let items: [ShowGridItem] = [.camera, .website(page), .add]
        #expect(
            LibraryGridViewController.indexOfShowMember(
                page.id.uuidString,
                in: items
            ) == 1
        )
    }

    // MARK: - Web Video sheet

    @MainActor @Test func aYouTubeLinkIsAVideoWithOrWithoutHTTPS() {
        #expect(AddWebsiteViewController.videoLink(from: "youtu.be/dQw4w9WgXcQ") != nil)
        #expect(
            AddWebsiteViewController.videoLink(
                from: "https://www.youtube.com/watch?v=dQw4w9WgXcQ"
            ) != nil
        )
    }

    @MainActor @Test func anOrdinaryPageOrNonsenseIsNotAVideo() {
        #expect(AddWebsiteViewController.videoLink(from: "example.com") == nil)
        #expect(AddWebsiteViewController.videoLink(from: "") == nil)
    }

    @MainActor @Test func aRecognisedVideoSaysHowItPlaysOnBothSheets() {
        for kind in [AddWebsiteViewController.Kind.website, .webVideo] {
            #expect(
                AddWebsiteViewController.fieldsFooter(
                    kind: kind,
                    rawURL: "https://vimeo.com/76979871",
                    hasTargetShow: true
                ) == "Plays fullscreen as a Vimeo video."
            )
        }
    }

    @MainActor @Test func theVideoSheetSaysWhenALinkIsNotAVideo() {
        #expect(
            AddWebsiteViewController.fieldsFooter(
                kind: .webVideo, rawURL: "example.com", hasTargetShow: true
            ) == "This isn't a YouTube, Vimeo or video file link."
        )
    }

    @MainActor @Test func theVideoSheetDoesNotComplainWhileTheLinkIsHalfTyped() {
        let footer = AddWebsiteViewController.fieldsFooter(
            kind: .webVideo, rawURL: "yout", hasTargetShow: false
        )
        #expect(footer == "Paste a YouTube or Vimeo link, or a link to a video file.")
    }

    @MainActor @Test func theWebsiteSheetKeepsItsOwnWords() {
        #expect(
            AddWebsiteViewController.fieldsFooter(
                kind: .website, rawURL: "example.com", hasTargetShow: false
            ) == "Saved sites show up here as you type."
        )
    }

    @MainActor @Test func pastingASentenceKeepsOnlyItsLink() {
        #expect(
            AddWebsiteViewController.firstLink(
                in: "Watch this: https://youtu.be/dQw4w9WgXcQ so good"
            ) == "https://youtu.be/dQw4w9WgXcQ"
        )
    }

    @MainActor @Test func pastingABareAddressKeepsItAsWritten() {
        let pasted = AddWebsiteViewController.firstLink(in: "  youtu.be/dQw4w9WgXcQ\n")
        #expect(pasted == "youtu.be/dQw4w9WgXcQ")
        #expect(AddWebsiteViewController.videoLink(from: pasted) != nil)
    }
}
