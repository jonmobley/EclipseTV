//
//  QuesoLink.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation
import LivePollKit

/// A queso.live presenter link the app opens itself (Associated Domains,
/// `applinks:queso.live`; the site lists the paths in
/// `/.well-known/apple-app-site-association`):
///
///     https://queso.live/host/poll/<id>    one poll in the editor
///     https://queso.live/host/live/<CODE>  a running poll's controls
///
/// Links people use to join a poll are not presenter links and stay in the browser.
enum QuesoLink: Equatable {
    case editPoll(id: String)
    case livePoll(code: String)

    /// The website's own address, plus the live one when it differs (a test server).
    static var hosts: Set<String> {
        var hosts: Set<String> = ["queso.live", "www.queso.live"]
        if let host = LivePollConfig.origin.host?.lowercased() { hosts.insert(host) }
        return hosts
    }

    /// Reads an opened link; nil for anything that is not a presenter link.
    init?(url: URL) {
        guard url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(), Self.hosts.contains(host) else { return nil }
        let parts = url.path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        // `url.path` is already decoded once; never decode again, and take only the
        // characters ids and codes use, so a link can't steer the app's calls elsewhere.
        guard parts.count == 3, parts[0] == "host" else { return nil }
        let value = parts[2]
        guard value.range(of: "^[A-Za-z0-9_-]{1,100}$", options: .regularExpression) != nil else { return nil }
        switch parts[1] {
        case "poll":
            self = .editPoll(id: value)
        case "live":
            let code = value.uppercased()
            guard code.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
            self = .livePoll(code: code)
        default:
            return nil
        }
    }
}
