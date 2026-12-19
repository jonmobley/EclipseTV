//
//  ScreensTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation
import Testing
import UIKit
@testable import EclipseiPhone

// MARK: - Stub server

/// Answers `ScreensClient` calls from a table, and remembers what was asked.
final class ScreensStubProtocol: URLProtocol {
    struct Answer {
        var status = 200
        var body = "{}"
    }
    nonisolated(unsafe) static var answers: [String: Answer] = [:]
    nonisolated(unsafe) static var requests: [URLRequest] = []
    nonisolated(unsafe) static var bodies: [Data] = []
    static let lock = NSLock()

    static func reset(_ answers: [String: Answer]) {
        lock.lock()
        defer { lock.unlock() }
        self.answers = answers
        requests = []
        bodies = []
    }

    static func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ScreensStubProtocol.self]
        return URLSession(configuration: config)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        var body = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let read = stream.read(&buffer, maxLength: buffer.count)
                if read <= 0 { break }
                body.append(buffer, count: read)
            }
            stream.close()
        }
        Self.lock.lock()
        Self.requests.append(request)
        Self.bodies.append(body)
        let key = "\(request.httpMethod ?? "GET") \(request.url?.path ?? "")"
        let answer = Self.answers[key]
        Self.lock.unlock()
        let response = HTTPURLResponse(
            url: request.url!, statusCode: answer?.status ?? 404, httpVersion: nil,
            headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data((answer?.body ?? "404 Not Found").utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private let screenJSON = """
{"id":"s1","name":"Lobby","online":true,"lastSeen":1797370186641,"liveCount":4,
 "nowPlaying":{"id":"f1","name":"Welcome","kind":"video","url":"/api/files/f1","mime":"video/mp4",
               "size":391947,"duration":4,"thumb":"/api/files/f1/thumb?v=1"},
 "nowPlayingFit":"fit","size":null,"reportedSize":{"width":1920,"height":1080},
 "playingPlaylistId":"p1","notice":null,"reportedMode":"choose","showing":"menu"}
"""

private let detailJSON = """
{"id":"s1","name":"Lobby","online":true,"lastSeen":1,"nowPlaying":null,"showing":"playing",
 "timezone":"America/Chicago","mode":"choose",
 "live":{"timezone":"","defaultPlaylistId":"p1","slots":[],"mode":"choose","menuPlaylistId":"m1",
  "playlists":[
   {"id":"p1","name":"Live","loop":true,"items":[]},
   {"id":"m1","name":"Menu","loop":true,"items":[
     {"itemId":"i1","id":"f1","name":"Welcome","kind":"video","url":"/api/files/f1","seconds":4,"fit":"fit","muted":false,"thumb":"/api/files/f1/thumb?v=1"},
     {"itemId":"i2","id":"f2","name":"Map","kind":"picture","url":"/api/files/f2","seconds":10,"fit":"fill","muted":true}
   ]}]}}
"""

// The stub's table is shared, so everything that uses it runs one at a time.
@Suite(.serialized)
@MainActor
struct ScreensTests {

    private func client(passcode: String? = "open-sesame") -> ScreensClient {
        ScreensClient(
            baseURL: URL(string: "https://screens.test")!, passcode: passcode,
            session: ScreensStubProtocol.session())
    }

    private func lastBody() throws -> [String: Any] {
        let data = try #require(ScreensStubProtocol.bodies.last)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    // MARK: Shapes and words

    @Test func decodesAScreenAsTheServerSendsIt() throws {
        let screen = try JSONDecoder().decode(ScreenSummary.self, from: Data(screenJSON.utf8))
        #expect(screen.name == "Lobby")
        #expect(screen.online)
        #expect(screen.showing == .menu)
        #expect(screen.nowPlaying?.stillPath == "/api/files/f1/thumb?v=1")
        #expect(ScreensText.status(screen) == "On the menu")
    }

    @Test func aScreenFromAnOlderServerStillDecodes() throws {
        let json = #"{"id":"s","name":"Old","online":false,"lastSeen":null,"nowPlaying":null}"#
        let screen = try JSONDecoder().decode(ScreenSummary.self, from: Data(json.utf8))
        #expect(screen.showing == nil)
        #expect(screen.notice == nil)
        #expect(ScreensText.status(screen) == "Offline · never connected")
    }

    @Test func anUnknownShowingWordIsTreatedAsNotSaid() throws {
        let json = #"{"id":"s","name":"New","online":true,"lastSeen":1,"nowPlaying":null,"showing":"karaoke"}"#
        let screen = try JSONDecoder().decode(ScreenSummary.self, from: Data(json.utf8))
        #expect(screen.showing == nil)
        #expect(ScreensText.status(screen) == "Connected")
    }

    @Test func theMenuIsThePublishedMenuPlaylist() throws {
        let detail = try JSONDecoder().decode(ScreenDetail.self, from: Data(detailJSON.utf8))
        #expect(detail.summary.name == "Lobby")
        #expect(detail.menuItems.map(\.name) == ["Welcome", "Map"])
        #expect(detail.menuItems[0].media.stillPath == "/api/files/f1/thumb?v=1")
        // A picture is its own still; a video without a thumbnail has none.
        #expect(detail.menuItems[1].media.stillPath == "/api/files/f2")
        #expect(ScreensMedia(id: "v", name: "", kind: "video", url: "/x", thumb: nil).stillPath == nil)
    }

    @Test func aScreenWithNoMenuHasNoPlayNowRows() {
        let detail = ScreenDetail(
            summary: ScreenSummary(id: "s", name: "S", online: true),
            live: .init(menuPlaylistId: nil, playlists: [.init(id: "p", items: [])]))
        #expect(detail.menuItems.isEmpty)
        #expect(ScreenDetail(summary: detail.summary, live: nil).menuItems.isEmpty)
    }

    @Test func statusWords() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let media = ScreensMedia(id: "f", name: "Welcome", kind: "video", url: "/f", thumb: nil)
        #expect(ScreensText.status(ScreenSummary(id: "s", name: "S", online: true, nowPlaying: media, showing: .playing)) == "Playing Welcome")
        #expect(ScreensText.status(ScreenSummary(id: "s", name: "S", online: true, showing: .blackout)) == "Blackout")
        #expect(ScreensText.status(ScreenSummary(id: "s", name: "S", online: true, showing: .screensaver)) == "Screensaver")
        let offline = ScreenSummary(id: "s", name: "S", online: false, lastSeen: (1_000_000 - 600) * 1000)
        #expect(ScreensText.status(offline, now: now) == "Offline · last seen 10 minutes ago")
        #expect(ScreensText.ago(from: now.addingTimeInterval(-30), to: now) == "just now")
        #expect(ScreensText.ago(from: now.addingTimeInterval(-3600), to: now) == "1 hour ago")
        #expect(ScreensText.ago(from: now.addingTimeInterval(-3 * 86400), to: now) == "3 days ago")
    }

    @Test func remoteStatusWords() {
        let online = ScreenSummary(id: "s", name: "S", online: true, showing: .menu)
        #expect(ScreensText.remoteStatus(online, ready: false) == "Connecting to the TV…")
        #expect(ScreensText.remoteStatus(online, ready: true) == "On the menu")
        let offline = ScreenSummary(id: "s", name: "S", online: false)
        #expect(ScreensText.remoteStatus(offline, ready: true) == "This TV is offline.")
    }

    @Test func remoteWordsMatchTheServer() {
        #expect(ScreensRemoteCommand.pause.wireValue == "pause")
        #expect(ScreensRemoteCommand.previous.wireValue == "previous")
        #expect(ScreensRemoteCommand.blackout.wireValue == "blackout")
        #expect(ScreensRemoteCommand.play(fileId: "abc_1").wireValue == "play:abc_1")
    }

    @Test func aNoticeIsOneLineOfAtMost140Characters() {
        #expect(ScreensText.cleanNotice("  Doors \n open   now ") == "Doors open now")
        #expect(ScreensText.cleanNotice(String(repeating: "a", count: 200)).count == 140)
        #expect(ScreensNoticeDuration.allCases.map(\.seconds) == [30, 60, 300, nil])
    }

    // MARK: Which build, which server

    @Test func offeredOnlyInDebugAndTestFlight() {
        #expect(ScreensConfig.offers(isDebug: true, receiptName: nil))
        #expect(ScreensConfig.offers(isDebug: false, receiptName: "sandboxReceipt"))
        #expect(!ScreensConfig.offers(isDebug: false, receiptName: "receipt"))
        #expect(!ScreensConfig.offers(isDebug: false, receiptName: nil))
    }

    @Test func serverAddressCanBeOverriddenWithAGoodAddressOnly() {
        #expect(ScreensConfig.serverURL(override: nil) == ScreensConfig.defaultServerURL)
        #expect(ScreensConfig.serverURL(override: "  ") == ScreensConfig.defaultServerURL)
        #expect(ScreensConfig.serverURL(override: "ftp://x.test") == ScreensConfig.defaultServerURL)
        #expect(ScreensConfig.serverURL(override: "http://localhost:4330").absoluteString == "http://localhost:4330")
    }

    /// Apple TV and the box TVs share one "Eclipse TV" heading; the TVs row is
    /// there only in builds that offer it.
    @Test func settingsShowsTVsRowOnlyWhenOffered() throws {
        func rows(offered: Bool) throws -> [String] {
            let settings = SettingsViewController()
            settings.offersScreens = offered
            settings.loadViewIfNeeded()
            let table = settings.tableView!
            let titles = (0..<settings.numberOfSections(in: table)).map {
                settings.tableView(table, titleForHeaderInSection: $0)
            }
            #expect(!titles.contains("Eclipse Screens"))
            let section = try #require(titles.firstIndex(of: "Eclipse TV"))
            return (0..<settings.tableView(table, numberOfRowsInSection: section)).compactMap { row in
                let cell = settings.tableView(table, cellForRowAt: IndexPath(row: row, section: section))
                return (cell.contentConfiguration as? UIListContentConfiguration)?.text
            }
        }
        #expect(try rows(offered: true) == ["Apple TV", "TVs"])
        #expect(try rows(offered: false) == ["Apple TV"])
    }

    // MARK: Calls

    @Test func listSendsThePasscodeAsABearerToken() async throws {
        ScreensStubProtocol.reset(["GET /api/screens": .init(body: "[\(screenJSON)]")])
        let screens = try await client().screens()
        #expect(screens.map(\.name) == ["Lobby"])
        let request = try #require(ScreensStubProtocol.requests.last)
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer open-sesame")
        // An app must not look like another website's page to the server's gate.
        #expect(request.value(forHTTPHeaderField: "Origin") == nil)
    }

    @Test func noPasscodeSendsNoHeader() async throws {
        ScreensStubProtocol.reset(["GET /api/screens": .init(body: "[]")])
        _ = try await client(passcode: nil).screens()
        #expect(ScreensStubProtocol.requests.last?.value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test func aPressNamesTheButtonAndStillOpenNamesNone() async throws {
        ScreensStubProtocol.reset(["POST /api/screens/s1/remote": .init(body: #"{"ready":true}"#)])
        #expect(try await client().remote(screenId: "s1", command: .play(fileId: "f2")))
        #expect(try lastBody()["action"] as? String == "play:f2")
        try await client().remote(screenId: "s1", command: nil)
        #expect(try lastBody().isEmpty)
    }

    @Test func notifyAllAndNotifyOne() async throws {
        ScreensStubProtocol.reset([
            "POST /api/notify": .init(status: 201, body: #"{"id":"n","screens":2}"#),
            "POST /api/notify/clear": .init(status: 204, body: ""),
        ])
        try await client().notify(text: "Doors open", screenIds: nil, duration: .untilCleared)
        var body = try lastBody()
        #expect(body["text"] as? String == "Doors open")
        #expect(body["screenIds"] as? String == "all")
        #expect(body["seconds"] is NSNull)

        try await client().notify(text: "Hi", screenIds: ["s1"], duration: .fiveMinutes)
        body = try lastBody()
        #expect(body["screenIds"] as? [String] == ["s1"])
        #expect(body["seconds"] as? Int == 300)

        try await client().clearNotice(screenIds: ["s1"])
        #expect(try lastBody()["screenIds"] as? [String] == ["s1"])
    }

    @Test func refusalsBecomeWords() async {
        #expect(ScreensClient.error(status: 401, data: Data(#"{"error":"Type the passcode","locked":true}"#.utf8)) == .locked)
        #expect(ScreensClient.error(status: 400, data: Data(#"{"error":"Choose at least one screen."}"#.utf8)) == .server("Choose at least one screen."))
        // A copy of the server from before Notify existed answers 404 with no reason.
        #expect(ScreensClient.error(status: 404, data: Data("404 Not Found".utf8)) == .notAvailable)
        #expect(ScreensClient.error(status: 500, data: Data()) == .server("Something went wrong on the server. Try again."))

        ScreensStubProtocol.reset([:])
        await #expect(throws: ScreensError.notAvailable) {
            try await client().notify(text: "x", screenIds: nil, duration: .oneMinute)
        }
    }

    // MARK: Pages

    private func listPage(passcode: String?) -> (ScreensViewController, saved: () -> [String?]) {
        let page = ScreensViewController()
        var saved: [String?] = []
        let session = ScreensStubProtocol.session()
        page.makeClient = {
            ScreensClient(baseURL: URL(string: "https://screens.test")!, passcode: passcode, session: session)
        }
        page.savePasscode = { saved.append($0) }
        page.hasPasscode = { passcode != nil }
        page.loadViewIfNeeded()
        return (page, { saved })
    }

    @Test func theListShowsScreensWithTheirStatus() async throws {
        ScreensStubProtocol.reset(["GET /api/screens": .init(body: "[\(screenJSON)]")])
        let (page, _) = listPage(passcode: nil)
        await page.load()
        #expect(page.tableView.numberOfRows(inSection: 0) == 1)
        let cell = page.tableView(page.tableView, cellForRowAt: IndexPath(row: 0, section: 0))
        let config = try #require(cell.contentConfiguration as? UIListContentConfiguration)
        #expect(config.text == "Lobby")
        #expect(config.secondaryText == "On the menu")
        #expect(page.navigationItem.rightBarButtonItems?.first?.accessibilityLabel == "Notify")
    }

    @Test func aLockedCopyAsksForThePasscode() async {
        ScreensStubProtocol.reset(["GET /api/screens": .init(status: 401, body: #"{"error":"x","locked":true}"#)])
        let (page, saved) = listPage(passcode: nil)
        await page.load()
        #expect(page.state == .locked(message: nil))
        #expect(page.tableView.numberOfRows(inSection: 0) == 2)
        #expect(page.navigationItem.rightBarButtonItems?.isEmpty != false)
        #expect(saved().isEmpty)
    }

    @Test func aSavedPasscodeThatStoppedWorkingIsForgotten() async {
        ScreensStubProtocol.reset(["GET /api/screens": .init(status: 401, body: #"{"locked":true}"#)])
        let (page, saved) = listPage(passcode: "old")
        await page.load()
        #expect(page.state == .locked(message: "The passcode has changed. Type the new one."))
        #expect(saved() == [nil])
    }

    @Test func noAnswerSaysSoAndKeepsAListAlreadyShown() async {
        ScreensStubProtocol.reset(["GET /api/screens": .init(status: 500, body: "")])
        let (page, _) = listPage(passcode: nil)
        await page.load()
        #expect(page.state == .failed("Something went wrong on the server. Try again."))

        ScreensStubProtocol.reset(["GET /api/screens": .init(body: "[\(screenJSON)]")])
        await page.load()
        ScreensStubProtocol.reset(["GET /api/screens": .init(status: 500, body: "")])
        await page.load()
        guard case .loaded(let screens) = page.state else {
            Issue.record("the list should stay")
            return
        }
        #expect(screens.count == 1)
    }

    @Test func theRemoteEnablesItsButtonsOnlyWhenTheBoxIsListening() async throws {
        ScreensStubProtocol.reset([
            "POST /api/screens/s1/remote": .init(body: #"{"ready":true}"#),
            "GET /api/screens/s1": .init(body: detailJSON),
        ])
        let screen = try JSONDecoder().decode(ScreenSummary.self, from: Data(screenJSON.utf8))
        let remote = ScreenRemoteViewController(screen: screen, client: client())
        remote.loadViewIfNeeded()
        #expect(!remote.isWorking)

        await remote.send(nil)
        await remote.refresh()
        #expect(remote.isWorking)
        #expect(remote.menuItems.map(\.name) == ["Welcome", "Map"])
        #expect(remote.tableView.numberOfRows(inSection: 0) == 2)
        #expect(remote.tableView(remote.tableView, titleForHeaderInSection: 0) == "Play Now")

        ScreensStubProtocol.reset(["POST /api/screens/s1/remote": .init(body: #"{"ready":false}"#)])
        await remote.send(.up)
        #expect(!remote.isWorking)
        #expect(try lastBody()["action"] as? String == "up")
    }

    @Test func notifyTargets() {
        let a = ScreenSummary(id: "a", name: "Lobby", online: true)
        let b = ScreenSummary(
            id: "b", name: "Gym", online: true,
            notice: ScreensNotice(id: "n", text: "Doors open", shown: true))
        #expect(ScreenNotifyViewController.Target.one(a).screenIds == ["a"])
        #expect(ScreenNotifyViewController.Target.one(a).title == "Notify Lobby")
        #expect(ScreenNotifyViewController.Target.one(a).currentNotice == nil)
        let all = ScreenNotifyViewController.Target.all([a, b])
        #expect(all.screenIds == nil)
        #expect(all.title == "Notify All TVs")
        #expect(all.currentNotice?.text == "Doors open")
    }

    @Test func notifyOffersClearOnlyWhenSomethingIsShowing() {
        ScreensStubProtocol.reset(["GET /api/messages": .init(body: "[]")])
        let quiet = ScreenNotifyViewController(
            target: .one(ScreenSummary(id: "a", name: "Lobby", online: true)), client: client())
        quiet.loadViewIfNeeded()
        #expect(quiet.numberOfSections(in: quiet.tableView) == 2)

        let showing = ScreenNotifyViewController(
            target: .one(ScreenSummary(
                id: "b", name: "Gym", online: true,
                notice: ScreensNotice(id: "n", text: "Doors open", shown: true))),
            client: client())
        showing.loadViewIfNeeded()
        #expect(showing.numberOfSections(in: showing.tableView) == 3)
        #expect(showing.tableView(showing.tableView, titleForFooterInSection: 2) == "Showing now: “Doors open”")
    }
}
