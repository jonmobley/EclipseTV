//
//  AppState.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation
import Combine

/// Stores per-file video playback settings (mute, loop, etc.) with persistence.
/// Media list state lives in `MediaDataSource`; this type is intentionally narrow.
@MainActor
class AppState: ObservableObject {
    // MARK: - Video Settings Per File
    private var videoSettings: [String: VideoSettings] = [:]
    
    struct VideoSettings: Codable {
        var isLooping: Bool = false
        var isMuted: Bool = false
        var volume: Float = 1.0
        var playbackRate: Float = 1.0
        var lastPosition: TimeInterval = 0
        /// Blend the loop point. nil = the default (on only for the shipped loop).
        var crossfadesLoop: Bool? = nil
    }
    
    private let videoSettingsKey = "EclipseTV.VideoSettings"
    private let defaults: UserDefaults

    // MARK: - Initialization
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        loadVideoSettings()
    }

    /// Settings are stored under the file's name, not its full path: the app's
    /// folders move when the app is updated, and a full path saved before the
    /// update would no longer match (Loop / Mute choices were lost).
    private static func storageKey(forPath path: String) -> String {
        (path as NSString).lastPathComponent
    }
    
    // MARK: - Video Settings Management
    func getVideoSettings(for path: String) -> VideoSettings {
        if let stored = videoSettings[Self.storageKey(forPath: path)] {
            return stored
        }
        // Default: videos shipped with the app (the Eclipse loop) loop until the user overrides it.
        var defaults = VideoSettings()
        if ShippedVideo.isShipped(path: path) {
            defaults.isLooping = true
        }
        return defaults
    }
    
    func setVideoSettings(_ settings: VideoSettings, for path: String) {
        videoSettings[Self.storageKey(forPath: path)] = settings
        saveVideoSettings()
    }
    
    func updateVideoSetting<T>(for path: String, keyPath: WritableKeyPath<VideoSettings, T>, value: T) {
        var settings = getVideoSettings(for: path)
        settings[keyPath: keyPath] = value
        setVideoSettings(settings, for: path)
    }
    
    // MARK: - Persistence
    private func saveVideoSettings() {
        if let data = try? JSONEncoder().encode(videoSettings) {
            defaults.set(data, forKey: videoSettingsKey)
        }
    }
    
    private func loadVideoSettings() {
        guard let data = defaults.data(forKey: videoSettingsKey),
              let settings = try? JSONDecoder().decode([String: VideoSettings].self, from: data) else {
            return
        }
        // Builds before 2026-12-14 saved full paths; re-key those by file name.
        var byName: [String: VideoSettings] = [:]
        for (key, value) in settings.sorted(by: { $0.key < $1.key }) {
            let name = Self.storageKey(forPath: key)
            // A key that already is a file name wins over an old full-path one.
            if byName[name] == nil || key == name {
                byName[name] = value
            }
        }
        videoSettings = byName
    }
}
