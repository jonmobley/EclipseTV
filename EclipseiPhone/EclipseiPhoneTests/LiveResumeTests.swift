//
//  LiveResumeTests.swift
//  EclipseiPhoneTests
//

import XCTest
@testable import EclipseiPhone

final class LiveResumeTests: XCTestCase {

    private let suite = "LiveResumeTests"
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func state(savedAt: Date) -> LiveResumeState {
        LiveResumeState(
            savedAt: savedAt,
            showId: UUID(),
            liveKind: .web,
            liveItemId: UUID().uuidString,
            isBlackout: true,
            screen: .liveViewer
        )
    }

    func testAFreshStateComesBackOnce() {
        let store = LiveResumeStore(defaults: defaults)
        let now = Date()
        let saved = state(savedAt: now)
        store.save(saved)

        XCTAssertEqual(store.take(now: now.addingTimeInterval(60)), saved)
        XCTAssertNil(store.take(now: now.addingTimeInterval(61)))
    }

    func testAnOldStateIsDropped() {
        let store = LiveResumeStore(defaults: defaults)
        let now = Date()
        store.save(state(savedAt: now))

        XCTAssertNil(store.take(now: now.addingTimeInterval(LiveResumeState.lifetime)))
        XCTAssertNil(defaults.data(forKey: LiveResumeStore.key))
    }

    func testSavingNothingClearsTheState() {
        let store = LiveResumeStore(defaults: defaults)
        store.save(state(savedAt: Date()))
        store.save(nil)

        XCTAssertNil(store.take())
    }
}
