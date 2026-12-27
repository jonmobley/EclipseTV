//
//  LibraryGridViewController+QuesoLink.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import LivePollKit
import UIKit

// MARK: - queso.live presenter links

extension LibraryGridViewController {

    /// Opens a queso.live presenter link: the poll's editor, or a running
    /// poll's controls. Nothing on the big screen changes.
    func openQuesoLink(_ link: QuesoLink) {
        guard LivePollAccountStore.isSignedIn else {
            promptLivePollSignIn { [weak self] in self?.openQuesoLink(link) }
            return
        }
        switch link {
        case .editPoll(let id):
            presentQuestPollEditor(pollId: id)
        case .livePoll(let code):
            openLiveQuesoLink(code: code)
        }
    }

    private func openLiveQuesoLink(code: String) {
        let store = QuestPollSessionStore.shared
        if store.session?.code == code {
            presentQuestPollHostController()
            return
        }
        if let running = store.session {
            showQuesoLinkNote(
                title: "Another Poll Is Running",
                message: "This iPhone is running room \(running.code). End it first to open room \(code) here."
            )
            return
        }
        Task { @MainActor [weak self] in
            let active = try? await LivePollAccountStore.client().activeSession(includeQA: true)
            guard let self else { return }
            guard let active, active.code == code else {
                self.showQuesoLinkNote(
                    title: "Poll Not Running",
                    message: "Room \(code) isn't running on your Queso account any more."
                )
                return
            }
            // Picks up the room (started on the website or the Mac) without
            // putting it on screen; its controls come up as usual.
            QuestPollSessionStore.shared.adopt(active, questionCount: active.questionCount)
            self.reloadLivePollTilesInPlace()
            self.startQuestPollStatusPolling()
            self.presentQuestPollHostController()
        }
    }

    private func showQuesoLinkNote(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}
