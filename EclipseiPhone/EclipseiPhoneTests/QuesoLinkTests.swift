//
//  QuesoLinkTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//
//  queso.live presenter links open the app: a poll's editor or a running
//  poll's controls. Join links and everything else stay in the browser.
//

import Foundation
import Testing
@testable import EclipseiPhone

struct QuesoLinkTests {

    private func link(_ text: String) -> QuesoLink? {
        QuesoLink(url: URL(string: text)!)
    }

    @Test func aPollEditorLinkOpensThatPoll() {
        #expect(link("https://queso.live/host/poll/3f2a-91") == .editPoll(id: "3f2a-91"))
        #expect(link("https://www.queso.live/host/poll/abc/") == .editPoll(id: "abc"))
    }

    @Test func aLivePollLinkOpensItsControls() {
        #expect(link("https://queso.live/host/live/abcd") == .livePoll(code: "ABCD"))
    }

    @Test func otherLinksStayInTheBrowser() {
        for text in [
            "https://queso.live/ABCD",
            "https://queso.live/join/ABCD",
            "https://queso.live/host",
            "https://queso.live/host/sessions",
            "https://queso.live/host/results/ABCD",
            "https://queso.live/host/poll",
            "https://queso.live/host/poll/a/b",
            "https://queso.live/host/live/AB-CD",
            "http://queso.live/host/poll/abc",
            "https://example.com/host/poll/abc",
            "https://moxieapps.io/eclipse/iphone#c=123456",
            "https://queso.live/host/poll/..%252F..%252Fv1",
            "https://queso.live/host/poll/..%2F..%2Fv1",
            "https://queso.live/host/poll/%2E%2E",
            "https://queso.live/host/poll/a%20b",
        ] {
            #expect(link(text) == nil, "\(text)")
        }
    }

    @Test func theAppListsQuesoLiveForAppLinks() throws {
        let entitlements = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("EclipseiPhone/EclipseiPhone.entitlements")
        let plist = try #require(
            try PropertyListSerialization.propertyList(from: Data(contentsOf: entitlements), format: nil)
                as? [String: Any]
        )
        let domains = plist["com.apple.developer.associated-domains"] as? [String] ?? []
        #expect(domains.contains("applinks:queso.live"))
        #expect(domains.contains("applinks:moxieapps.io"))
    }
}
