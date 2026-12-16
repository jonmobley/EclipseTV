//
//  TVConnectLink.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation

/// The link in the QR code an Eclipse Apple TV shows beside its pairing code:
///
///     https://moxieapps.io/eclipse/iphone#c=123456&tv=Living%20Room
///
/// The code rides after the "#", so it never reaches the web server. With the iPhone app
/// installed, the camera opens the app (Associated Domains, `applinks:moxieapps.io`) and the
/// app connects to that TV with no typing. Without the app the page offers it, as before.
/// `eclipse://tv?c=123456&tv=Living%20Room` is read the same way.
struct TVConnectLink: Equatable {
    /// The six digits on the TV, normalized.
    let code: String
    /// The TV's name on the network (its Multipeer display name), when the link has one.
    let tvName: String?

    static let webHost = "moxieapps.io"
    static let webPath = "/eclipse/iphone"
    static let appHost = "tv"

    init?(code: String, tvName: String?) {
        let pin = PeerPairing.normalizePIN(code)
        guard PeerPairing.isValidPIN(pin) else { return nil }
        self.code = pin
        let name = tvName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.tvName = name.isEmpty ? nil : String(name.prefix(100))
    }

    /// Reads a scanned or opened link; nil for anything that is not a TV's connect link
    /// (including the plain page address an older Apple TV build shows, which has no code).
    init?(url: URL) {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let scheme = parts.scheme?.lowercased()
        let host = parts.host?.lowercased()
        let fields: String?
        if scheme == "https", host == Self.webHost || host == "www." + Self.webHost,
           parts.path.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/")) == "eclipse/iphone" {
            fields = parts.percentEncodedFragment
        } else if scheme == "eclipse", host == Self.appHost {
            fields = parts.percentEncodedQuery
        } else {
            return nil
        }
        guard let fields, let items = URLComponents(string: "?" + fields)?.queryItems else { return nil }
        let value = { (name: String) in items.first(where: { $0.name == name })?.value }
        guard let code = value("c") else { return nil }
        self.init(code: code, tvName: value("tv"))
    }

    /// The web link for this code and TV, encoded as the Apple TV encodes it in its QR code
    /// (`EmptyStateView.connectURL` there): all but plain letters, digits and - . _ ~.
    var url: URL? {
        let plain = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        let encode = { (value: String) in value.addingPercentEncoding(withAllowedCharacters: plain) ?? "" }
        let name = tvName.map { "&tv=" + encode($0) } ?? ""
        return URL(string: "https://\(Self.webHost)\(Self.webPath)#c=" + encode(code) + name)
    }
}
