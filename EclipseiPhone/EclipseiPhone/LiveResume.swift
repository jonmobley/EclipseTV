//
//  LiveResume.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation

/// What was live and on screen as the app was left, so a relaunch can put it back.
struct LiveResumeState: Codable, Equatable {

    /// The full-screen page that was covering the Show.
    enum Screen: String, Codable {
        case camera
        /// The browser or PDF reader for the live website / PDF.
        case liveViewer
    }

    var savedAt: Date
    var showId: UUID?
    var liveKind: ShowLiveItemKind?
    var liveItemId: String?
    var isBlackout = false
    var screen: Screen?

    /// How long a saved state is worth putting back. After a night away the app
    /// starts fresh, so yesterday's show never appears on the TV by surprise.
    static let lifetime: TimeInterval = 4 * 60 * 60

    func isFresh(at now: Date) -> Bool {
        let age = now.timeIntervalSince(savedAt)
        return age >= 0 && age < Self.lifetime
    }
}

/// Keeps one `LiveResumeState` on this phone.
struct LiveResumeStore {

    static let key = "EclipseTV.live.resume"

    var defaults: UserDefaults = .standard

    func save(_ state: LiveResumeState?) {
        guard let state, let data = try? JSONEncoder().encode(state) else {
            defaults.removeObject(forKey: Self.key)
            return
        }
        defaults.set(data, forKey: Self.key)
    }

    /// Returns the saved state if still fresh, and forgets it either way, so a state
    /// that crashes the app while being restored is never tried twice.
    func take(now: Date = Date()) -> LiveResumeState? {
        guard let data = defaults.data(forKey: Self.key) else { return nil }
        defaults.removeObject(forKey: Self.key)
        guard let state = try? JSONDecoder().decode(LiveResumeState.self, from: data),
              state.isFresh(at: now) else { return nil }
        return state
    }
}
