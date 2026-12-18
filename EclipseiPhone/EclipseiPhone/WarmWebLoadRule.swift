//
//  WarmWebLoadRule.swift
//  EclipseiPhone
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation

/// When a warm website view must load its bookmark again.
///
/// Most sites redirect (http → https, apple.com → www.apple.com, a trailing slash,
/// tracking parameters), so the page a web view ends on rarely spells the saved
/// URL exactly. Comparing them exactly reloaded the page from scratch on every card
/// tap and every fullscreen open: a black stage for seconds, and any browsing the
/// operator had done thrown away.
enum WarmWebLoadRule {

    /// - Parameters:
    ///   - current: The page the web view is on (`WKWebView.url`).
    ///   - target: The bookmark's saved URL.
    ///   - loadedTarget: The bookmark URL this view last loaded (nil = never).
    static func needsLoad(current: URL?, target: URL, loadedTarget: URL?) -> Bool {
        guard let current, current.scheme != "about" else { return true }
        // Loaded for this bookmark already: wherever it redirected, or the operator
        // browsed, is that bookmark's page. Only a changed bookmark reloads.
        if let loadedTarget, loadedTarget.absoluteString == target.absoluteString {
            return false
        }
        return !isSameDestination(current, target)
    }

    /// Same page up to the usual redirect differences: http vs https, a leading
    /// "www.", host case, a default port and a trailing slash.
    static func isSameDestination(_ a: URL, _ b: URL) -> Bool {
        guard let ka = key(a), let kb = key(b) else {
            return a.absoluteString == b.absoluteString
        }
        return ka == kb
    }

    private static func key(_ url: URL) -> String? {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = parts.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              var host = parts.host?.lowercased()
        else { return nil }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        parts.scheme = "https"
        parts.host = host
        if parts.port == 80 || parts.port == 443 { parts.port = nil }
        var path = parts.percentEncodedPath
        while path.hasSuffix("/") { path.removeLast() }
        parts.percentEncodedPath = path
        parts.fragment = nil
        return parts.string
    }
}
