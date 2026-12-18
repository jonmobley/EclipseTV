//
//  WarmWebLoadRuleTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation
import Testing
@testable import EclipseiPhone

struct WarmWebLoadRuleTests {

    private func url(_ s: String) -> URL { URL(string: s)! }

    @Test func usualRedirectsCountAsLoaded() {
        let saved = url("http://apple.com")
        for landed in [
            "https://apple.com", "https://www.apple.com/", "http://www.apple.com",
            "https://WWW.Apple.com:443/", "https://apple.com/#top",
        ] {
            #expect(
                !WarmWebLoadRule.needsLoad(current: url(landed), target: saved, loadedTarget: nil),
                "\(landed)"
            )
        }
    }

    @Test func otherPagesNeedALoad() {
        let saved = url("https://apple.com")
        #expect(WarmWebLoadRule.needsLoad(
            current: url("https://apple.com/iphone"), target: saved, loadedTarget: nil
        ))
        #expect(WarmWebLoadRule.needsLoad(
            current: url("https://example.com"), target: saved, loadedTarget: nil
        ))
    }

    @Test func neverLoadedOrBlankNeedsALoad() {
        let saved = url("https://apple.com")
        #expect(WarmWebLoadRule.needsLoad(current: nil, target: saved, loadedTarget: nil))
        #expect(WarmWebLoadRule.needsLoad(
            current: url("about:blank"), target: saved, loadedTarget: saved
        ))
    }

    @Test func pageLoadedForThisBookmarkIsKeptWhereverItWent() {
        // Redirected with parameters, or the operator browsed on.
        let saved = url("http://news.example.com")
        #expect(!WarmWebLoadRule.needsLoad(
            current: url("https://news.example.com/story/42?ref=home"),
            target: saved,
            loadedTarget: saved
        ))
    }

    @Test func changedBookmarkReloads() {
        #expect(WarmWebLoadRule.needsLoad(
            current: url("https://old.example.com/"),
            target: url("https://new.example.com"),
            loadedTarget: url("https://old.example.com")
        ))
    }
}
