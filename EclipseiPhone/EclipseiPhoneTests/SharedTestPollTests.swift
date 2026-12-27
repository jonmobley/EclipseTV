//
//  SharedTestPollTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//
//  The shared test polls (`eclipsepro/shared-test-polls`, beside this repo as
//  the project's packages are) read the same way on the iPhone as on the
//  server, the website and the Mac: opened in the editor and saved untouched,
//  each must go back exactly as it came.
//

import Foundation
import LivePollKit
import Testing
@testable import EclipseiPhone

struct SharedTestPollTests {

    private static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // EclipseiPhoneTests
        .deletingLastPathComponent()  // EclipseiPhone
        .deletingLastPathComponent()  // EclipseTV
        .deletingLastPathComponent()  // the folder holding both repos
        .appendingPathComponent("eclipsepro/shared-test-polls")

    @Test(arguments: ["everything-poll", "quiz", "plain-poll"])
    func comesBackFromTheEditorUnchanged(_ name: String) throws {
        let original = try Data(contentsOf: Self.folder.appendingPathComponent("\(name).json"))
        let opened = try JSONDecoder().decode(LivePollDeck.self, from: original)
        var draft = QuestPollDraft(deck: opened)
        draft.id = opened.id
        let saved = try JSONEncoder().encode(draft.deck())
        let expected = try #require(try JSONSerialization.jsonObject(with: original) as? NSDictionary)
        let actual = try #require(try JSONSerialization.jsonObject(with: saved) as? NSDictionary)
        #expect(actual == expected, "\(name) changed on its way through the iPhone editor")
    }
}
