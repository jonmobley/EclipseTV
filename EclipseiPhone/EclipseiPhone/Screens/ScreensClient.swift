//
//  ScreensClient.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation

/// What can go wrong talking to Eclipse Screens, in words a person can read.
enum ScreensError: Error, Equatable {
    /// The copy wants its passcode (none sent, or the wrong one).
    case locked
    /// This copy does not have the call (an older server).
    case notAvailable
    /// The server said why.
    case server(String)
    /// No answer.
    case offline

    var message: String {
        switch self {
        case .locked: return "That passcode is not right. Check it and try again."
        case .notAvailable: return "This copy of Eclipse Screens cannot do that yet."
        case .server(let text): return text
        case .offline: return "Can't reach Eclipse Screens. Check the internet connection and try again."
        }
    }
}

/// Talks to the Eclipse Screens server with the same calls as its website.
///
/// Apps send the passcode itself as a bearer token; the website's cookie is not used.
struct ScreensClient {

    let baseURL: URL
    let passcode: String?
    var session: URLSession = .shared

    /// A client for the configured copy with the passcode saved on this device.
    static func current() -> ScreensClient {
        ScreensClient(baseURL: ScreensConfig.serverURL, passcode: ScreensConfig.passcode)
    }

    // MARK: - Calls

    /// Every connected screen.
    func screens() async throws -> [ScreenSummary] {
        try await get("/api/screens")
    }

    /// One screen with what it was last sent.
    func screen(id: String) async throws -> ScreenDetail {
        try await get("/api/screens/\(id)")
    }

    /// A button press for the box, or with no command "the remote is still open".
    /// - Returns: Whether the box is listening for presses.
    @discardableResult
    func remote(screenId: String, command: ScreensRemoteCommand?) async throws -> Bool {
        struct Status: Decodable { let ready: Bool }
        var body: [String: Any] = [:]
        if let command { body["action"] = command.wireValue }
        let status: Status = try await send("POST", "/api/screens/\(screenId)/remote", body: body)
        return status.ready
    }

    /// Shows a notification on the named screens, or on all of them when `screenIds` is nil.
    func notify(text: String, screenIds: [String]?, duration: ScreensNoticeDuration) async throws {
        let body: [String: Any] = [
            "text": text,
            "screenIds": screenIds.map { $0 as Any } ?? "all",
            "seconds": duration.seconds.map { $0 as Any } ?? NSNull(),
        ]
        _ = try await data("POST", "/api/notify", body: body)
    }

    /// Takes the notification off the named screens, or off all of them when `screenIds` is nil.
    func clearNotice(screenIds: [String]?) async throws {
        let body: [String: Any] = ["screenIds": screenIds.map { $0 as Any } ?? "all"]
        _ = try await data("POST", "/api/notify/clear", body: body)
    }

    /// Messages written ahead of time on the website.
    func savedMessages() async throws -> [ScreensSavedMessage] {
        try await get("/api/messages")
    }

    /// The full address of a file or thumbnail the server named, e.g. `/api/files/abc`.
    func fileURL(path: String) -> URL? {
        URL(string: path, relativeTo: baseURL)?.absoluteURL
    }

    // MARK: - Requests

    func request(_ method: String, _ path: String, body: [String: Any]? = nil) -> URLRequest {
        var request = URLRequest(url: URL(string: path, relativeTo: baseURL)!.absoluteURL)
        request.httpMethod = method
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        if let passcode, !passcode.isEmpty {
            request.setValue("Bearer \(passcode)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        return request
    }

    private func get<T: Decodable>(_ path: String) async throws -> T {
        try await send("GET", path, body: nil)
    }

    private func send<T: Decodable>(_ method: String, _ path: String, body: [String: Any]?) async throws -> T {
        let data = try await data(method, path, body: body)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw ScreensError.server("Eclipse Screens sent an answer this app does not understand.")
        }
    }

    private func data(_ method: String, _ path: String, body: [String: Any]?) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request(method, path, body: body))
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw ScreensError.offline
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if (200..<300).contains(status) { return data }
        throw Self.error(status: status, data: data)
    }

    /// Turns a refusal into words. The server answers `{ "error": "…" }`.
    static func error(status: Int, data: Data) -> ScreensError {
        struct Refusal: Decodable { let error: String? }
        if status == 401 { return .locked }
        let said = (try? JSONDecoder().decode(Refusal.self, from: data))?.error
        if let said, !said.isEmpty { return .server(said) }
        if status == 404 || status == 405 { return .notAvailable }
        return .server("Something went wrong on the server. Try again.")
    }
}
