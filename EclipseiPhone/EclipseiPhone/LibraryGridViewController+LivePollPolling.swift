//
//  LibraryGridViewController+LivePollPolling.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import LivePollKit
import UIKit

// MARK: - Status polling / busy chrome

extension LibraryGridViewController {

    // MARK: - Status polling

    func startQuestPollStatusPolling() {
        stopQuestPollStatusPolling()
        guard QuestPollSessionStore.shared.session != nil else { return }
        questPollStatusPollTask = Task { @MainActor [weak self] in
            // Refreshes in a row that could not reach Queso.
            var failures = 0
            while !Task.isCancelled {
                let delay = QuestPollStatusPoll.delay(afterFailures: failures)
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                // The loop body reads only shared stores, so `self` is a liveness
                // check: stop polling once the grid is gone.
                guard self != nil, !Task.isCancelled else { return }
                guard let session = QuestPollSessionStore.shared.session,
                      LivePollAccountStore.isSignedIn,
                      !QuestPollSessionStore.shared.isControlInFlight
                else {
                    if QuestPollSessionStore.shared.session == nil { return }
                    continue
                }
                let result: Result<LivePollSession, Error>
                do {
                    result = .success(try await LivePollAccountStore.client().fetchSession(
                        joinCode: session.code,
                        includeInbox: session.mode == .qa
                    ))
                } catch {
                    result = .failure(error)
                }
                // A tap or End may have changed the room while this was in flight.
                guard !Task.isCancelled,
                      !QuestPollSessionStore.shared.isControlInFlight,
                      QuestPollSessionStore.shared.session?.code == session.code
                else { continue }
                if QuestPollStatusPoll.roomIsGone(result) {
                    // Ended on the Mac or the website: close it here too.
                    await self?.endQuestPollSession(clearAccount: false, notifyServer: false)
                    self?.showPresentationToast(session.mode == .qa ? "Q&A ended" : "Poll ended")
                    return
                }
                let wasInTrouble = QuestPollStatusPoll.showsReconnecting(failures: failures)
                switch result {
                case .success(let updated):
                    failures = 0
                    QuestPollSessionStore.shared.adopt(updated)
                    if wasInTrouble {
                        self?.showPresentationToast("Connected to Queso")
                    }
                case .failure:
                    // Transient: keep the last known state, wait longer, and
                    // tell the presenter once it is more than a blip.
                    failures += 1
                    if QuestPollStatusPoll.showsReconnecting(failures: failures), !wasInTrouble {
                        self?.showPresentationToast(
                            "Can't reach Queso · reconnecting…", duration: nil
                        )
                    }
                }
            }
        }
    }

    func stopQuestPollStatusPolling() {
        questPollStatusPollTask?.cancel()
        questPollStatusPollTask = nil
    }

    // MARK: - Chrome helpers

    func presentQuestPollBusy(message: String) -> UIAlertController {
        let alert = UIAlertController(
            title: nil, message: message, preferredStyle: .alert
        )
        let indicator = UIActivityIndicatorView(style: .medium)
        indicator.translatesAutoresizingMaskIntoConstraints = false
        indicator.startAnimating()
        alert.view.addSubview(indicator)
        NSLayoutConstraint.activate([
            indicator.centerYAnchor.constraint(equalTo: alert.view.centerYAnchor),
            indicator.leadingAnchor.constraint(
                equalTo: alert.view.leadingAnchor, constant: 20
            )
        ])
        present(alert, animated: true)
        return alert
    }

    /// Shows `error` on top of whatever is open (the Questions or Controls
    /// sheet), so a failed tap is never silently dropped behind it.
    func presentQuestPollError(
        _ error: Error,
        fallback: String = "Could not start the poll."
    ) {
        let message = (error as? LivePollError)?.userMessage ?? fallback
        let alert = UIAlertController(
            title: "Poll", message: message, preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        var host: UIViewController = self
        while let next = host.presentedViewController, !next.isBeingDismissed {
            host = next
        }
        host.present(alert, animated: true)
    }

}

/// Decisions for the 2-second room refresh.
enum QuestPollStatusPoll {
    /// Seconds between refreshes while Queso answers.
    static let normalDelay: TimeInterval = 2
    /// Longest wait between tries while it doesn't.
    static let maxDelay: TimeInterval = 10

    /// Waits 2 s normally, then longer after each refresh that failed
    /// (2, 4, 8, 10 s…), so a dead network isn't hammered and the battery
    /// is spared; the first success goes back to every 2 s.
    static func delay(afterFailures failures: Int) -> TimeInterval {
        guard failures > 0 else { return normalDelay }
        return min(maxDelay, normalDelay * pow(2, Double(failures - 1)))
    }

    /// Two misses in a row (about 4 s) is more than a blip: show the notice.
    static func showsReconnecting(failures: Int) -> Bool {
        failures >= 2
    }

    /// True when the room was ended elsewhere or no longer exists.
    static func roomIsGone(_ result: Result<LivePollSession, Error>) -> Bool {
        switch result {
        case .success(let session):
            return session.phase == .ended
        case .failure(let error):
            if case .server(let message) = error as? LivePollError {
                return message.localizedCaseInsensitiveContains("not found")
            }
            return false
        }
    }

}
