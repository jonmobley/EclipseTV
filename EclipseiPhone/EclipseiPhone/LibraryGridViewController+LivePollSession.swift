//
//  LibraryGridViewController+LivePollSession.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import LivePollKit
import UIKit

/// How the deck picker applies a selection.
enum QuestPollPickerMode {
    /// Create a new ShowLivePoll card in `showId`.
    case add(showId: UUID)
    /// Rebind an existing card's pollId / title.
    case replace(UUID)
    /// Start (or replace) a live room for an existing card.
    case start(ShowLivePoll)
}

// MARK: - Session lifecycle / ribbon control

extension LibraryGridViewController {

    /// Opens the in-app editor for one saved poll (card ⋯ → Edit Poll),
    /// asking for the email sign-in first when signed out.
    func presentQuestPollEditor(pollId: String) {
        guard LivePollAccountStore.isSignedIn else {
            promptLivePollSignIn { [weak self] in
                self?.presentQuestPollEditor(pollId: pollId)
            }
            return
        }
        present(
            QuestPollEditorViewController.makeNavigation(target: .existing(pollId: pollId)),
            animated: true
        )
    }

    /// Ends the active room (best-effort), clears local state, drops the overlay.
    ///
    /// - Parameter notifyServer: false when the room is already gone (ended on
    ///   the Mac or website), so only the phone's state is cleared.
    func endQuestPollSession(clearAccount: Bool, notifyServer: Bool = true) async {
        stopQuestPollStatusPolling()
        if notifyServer,
           let session = QuestPollSessionStore.shared.session,
           LivePollAccountStore.isSignedIn {
            do {
                _ = try await LivePollAccountStore.client().control(
                    joinCode: session.code,
                    command: .end
                )
            } catch {
                // Room may already be gone; still clear local state.
            }
        }
        QuestPollSessionStore.shared.clear()
        if clearAccount {
            LivePollAccountStore.signOut()
        }
        if ExternalDisplayManager.shared.isQuestPollLive {
            ExternalDisplayManager.shared.stopWebAndRestoreLibrary()
        }
        refreshLivePollPresentation()
    }

    /// Confirms End Poll from the tile menu.
    func confirmEndQuestPoll() {
        guard let session = QuestPollSessionStore.shared.session else { return }
        let isQA = session.mode == .qa
        let alert = UIAlertController(
            title: isQA ? "End Q&A?" : "End Poll?",
            message: isQA
                ? "Closes the Q&A for everyone and takes it off the screen."
                : "Closes the room for everyone and takes the poll off the screen.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: isQA ? "End Q&A" : "End Poll", style: .destructive) {
            [weak self] _ in
            Task { @MainActor in
                await self?.endQuestPollSession(clearAccount: false)
            }
        })
        present(alert, animated: true)
    }

    // MARK: - Sign-in / picker / start

    /// Opens the deck list, prompting for email sign-in when needed.
    func presentQuestPollPickerOrLink(mode: QuestPollPickerMode) {
        if LivePollAccountStore.isSignedIn {
            presentQuestPollPicker(mode: mode)
            return
        }
        promptLivePollSignIn(mode: mode)
    }

    /// Email sign-in, then `action` (no poll picker).
    func promptLivePollSignIn(then action: @escaping () -> Void) {
        let migrate = LivePollAccountStore.prepareEmailSignInPrompt()
        let signIn = LivePollSignInViewController(showsMigrationMessage: migrate)
        let nav = UINavigationController(rootViewController: signIn)
        nav.modalPresentationStyle = .formSheet
        nav.preferredContentSize = LivePollSignInViewController.sheetSize
        signIn.onSignedIn = { [weak nav] in
            nav?.dismiss(animated: true, completion: action)
        }
        present(nav, animated: true)
    }

    func promptLivePollSignIn(mode: QuestPollPickerMode) {
        let migrate = LivePollAccountStore.prepareEmailSignInPrompt()
        let signIn = LivePollSignInViewController(showsMigrationMessage: migrate)
        let nav = UINavigationController(rootViewController: signIn)
        nav.modalPresentationStyle = .formSheet
        nav.preferredContentSize = LivePollSignInViewController.sheetSize
        signIn.onSignedIn = { [weak self, weak nav] in
            guard let self, let nav else { return }
            nav.setViewControllers(
                [self.makeQuestPollPicker(mode: mode)],
                animated: true
            )
        }
        present(nav, animated: true)
    }

    func presentQuestPollPicker(mode: QuestPollPickerMode) {
        let nav = UINavigationController(
            rootViewController: makeQuestPollPicker(mode: mode)
        )
        nav.modalPresentationStyle = .formSheet
        present(nav, animated: true)
    }

    private func makeQuestPollPicker(
        mode: QuestPollPickerMode
    ) -> QuestPollPickerViewController {
        let picker = QuestPollPickerViewController()
        picker.onPick = { [weak self] poll in
            picker.dismiss(animated: true) {
                self?.handleQuestPollPick(poll, mode: mode)
            }
        }
        return picker
    }

    func handleQuestPollPick(_ poll: LivePollDeckSummary, mode: QuestPollPickerMode) {
        switch mode {
        case .add(let showId):
            let item = LivePollStore.shared.create(
                pollId: poll.id,
                title: poll.title,
                questionCount: poll.questionCount,
                showId: showId
            )
            revealAddedShowMember(id: ShowLivePollToken.token(for: item.id))
        case .replace(let membershipId):
            LivePollStore.shared.replace(id: membershipId, with: poll)
            if QuestPollSessionStore.shared.membershipId == membershipId {
                Task { @MainActor [weak self] in
                    await self?.endQuestPollSession(clearAccount: false)
                }
            }
        case .start(let item):
            LivePollStore.shared.replace(id: item.id, with: poll)
            if let updated = LivePollStore.shared.poll(id: item.id) {
                confirmStartOrReplaceQuestPoll(updated)
            } else {
                confirmStartOrReplaceQuestPoll(item)
            }
        }
    }

    /// Starts a room for `item`, or rejoins one already running its deck
    /// (after a relaunch, or started from another device such as the Mac).
    ///
    /// `showOnScreen: false` opens the room without putting the join QR on
    /// the TV (people may already have a printed or shared QR), so it needs
    /// no AirPlay / HDMI.
    func confirmStartOrReplaceQuestPoll(_ item: ShowLivePoll, showOnScreen: Bool = true) {
        if showOnScreen {
            guard ensureQuestPollDestination() else { return }
        }
        let hasLocal = QuestPollSessionStore.shared.session != nil
        if hasLocal {
            presentReplaceConfirm(for: item, running: nil, showOnScreen: showOnScreen)
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let active = await self.fetchActiveQuestPoll()
            let decision: LivePollStartDecision
            if let active, active.phase != .ended, active.mode == .qa || item.isQA {
                // Q&A rooms have no deck: resume one only from a Q&A card.
                decision = active.mode == .qa && item.isQA ? .resume(active) : .replace(running: active)
            } else {
                decision = LivePollStartDecision.decide(
                    hasLocalSession: false,
                    active: active,
                    matchingDeckId: item.pollId,
                    matchingDeckTitle: item.title
                )
            }
            switch decision {
            case .start:
                self.startQuestPoll(item, showOnScreen: showOnScreen)
            case .resume(let session):
                self.resumeQuestPoll(session, for: item, showOnScreen: showOnScreen)
            case .replace(let running):
                self.presentReplaceConfirm(for: item, running: running, showOnScreen: showOnScreen)
            }
        }
    }

    private func presentReplaceConfirm(
        for item: ShowLivePoll,
        running: LivePollSession?,
        showOnScreen: Bool = true
    ) {
        let runningSession = running ?? QuestPollSessionStore.shared.session
        let message: String
        if let running {
            let runningName = running.mode == .qa ? "A Q&A" : running.deckTitle
            message = "\(runningName) is live in room \(running.code), "
                + "possibly from another device. End it and start \(item.title)?"
        } else {
            let current = runningSession?.mode == .qa ? "Q&A" : "room"
            message = "Ends the current \(current) and starts \(item.title)."
        }
        let involvesQA = item.isQA || runningSession?.mode == .qa
        let alert = UIAlertController(
            title: involvesQA ? "Replace Q&A?" : "Replace Poll?",
            message: message,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Replace", style: .destructive) {
            [weak self] _ in
            Task { @MainActor in
                await self?.endQuestPollSession(clearAccount: false)
                self?.startQuestPoll(item, showOnScreen: showOnScreen)
            }
        })
        present(alert, animated: true)
    }

    /// Server's active account room, or nil when none, signed out, or unreachable.
    private func fetchActiveQuestPoll() async -> LivePollSession? {
        guard LivePollAccountStore.isSignedIn else { return nil }
        do {
            return try await LivePollAccountStore.client().activeSession(includeQA: true)
        } catch {
            return nil
        }
    }

    func startQuestPoll(_ item: ShowLivePoll, showOnScreen: Bool = true) {
        if showOnScreen {
            guard ensureQuestPollDestination() else { return }
        }
        guard LivePollAccountStore.isSignedIn else {
            // Carry on with this card once signed in, rather than landing on the
            // poll picker and making the user choose the deck again.
            promptLivePollSignIn { [weak self] in
                self?.confirmStartOrReplaceQuestPoll(item, showOnScreen: showOnScreen)
            }
            return
        }
        let busy = presentQuestPollBusy(message: "Starting…")
        Task { @MainActor [weak self] in
            do {
                let client = LivePollAccountStore.client()
                let session: LivePollSession
                if item.isQA {
                    let response = try await client.startQASession(title: item.title)
                    session = try await client.fetchSession(
                        joinCode: response.joinCode, includeInbox: true
                    )
                } else {
                    let response = try await client.startSession(deckId: item.pollId)
                    if let created = response.session {
                        session = created
                    } else {
                        session = try await client.fetchSession(joinCode: response.joinCode)
                    }
                }
                QuestPollSessionStore.shared.adopt(
                    session,
                    questionCount: max(item.questionCount, session.questionCount),
                    membershipId: item.id
                )
                busy.dismiss(animated: true) {
                    if showOnScreen {
                        self?.presentQuestPollLive()
                    } else {
                        self?.didOpenQuestPollOffScreen()
                    }
                }
            } catch LivePollError.unauthorized {
                // A saved sign-in the server no longer accepts used to end in
                // "Sign in required." with no way to sign in. Re-prompt instead.
                let stale = await LibraryGridViewController.isQuestPollSignInStale()
                busy.dismiss(animated: true) {
                    guard let self else { return }
                    guard stale else {
                        self.presentQuestPollError(LivePollError.unauthorized)
                        return
                    }
                    LivePollAccountStore.signOut()
                    self.promptLivePollSignIn { [weak self] in
                        self?.confirmStartOrReplaceQuestPoll(item, showOnScreen: showOnScreen)
                    }
                }
            } catch {
                // The service's own words for a deleted poll mean nothing to
                // a presenter; say what happened and offer another poll.
                let deleted = await LibraryGridViewController.isQuestPollDeleted(item)
                busy.dismiss(animated: true) {
                    if deleted {
                        self?.presentQuestPollDeleted(item)
                    } else {
                        self?.presentQuestPollError(error)
                    }
                }
            }
        }
    }

    /// True when the saved account token is rejected outright.
    ///
    /// 403s also come from rooms owned by another account, so a failed start alone
    /// doesn't prove the sign-in is bad; the deck list needs only a valid account.
    private static func isQuestPollSignInStale() async -> Bool {
        do {
            _ = try await LivePollAccountStore.client().listDecks()
            return false
        } catch LivePollError.unauthorized {
            return true
        } catch {
            return false
        }
    }

    /// Adopts a room already running `item`'s deck and goes live on it,
    /// instead of ending it. The card's own question count is the fallback
    /// while the room is still in the lobby.
    private func resumeQuestPoll(
        _ session: LivePollSession,
        for item: ShowLivePoll,
        showOnScreen: Bool = true
    ) {
        QuestPollSessionStore.shared.adopt(
            session,
            questionCount: session.questionCount > 0
                ? session.questionCount
                : item.questionCount,
            membershipId: item.id
        )
        if showOnScreen {
            presentQuestPollLive()
            showPresentationToast(
                session.mode == .qa ? "Rejoined the open Q&A" : "Rejoined room \(session.code)"
            )
        } else {
            // "Start Without Showing" is for getting the join QR: same as a fresh start.
            didOpenQuestPollOffScreen()
        }
        if session.mode == .qa {
            // The active-room lookup leaves out the question list.
            Task { @MainActor in
                if let full = try? await LivePollAccountStore.client().fetchSession(
                    joinCode: session.code, includeInbox: true
                ), QuestPollSessionStore.shared.session?.code == full.code {
                    QuestPollSessionStore.shared.adopt(full)
                }
            }
        }
    }

    // MARK: - Ribbon cues

    /// Moves the room to the tapped cue (LivePollKit `LivePollCues`, shared
    /// with the Mac). Only reopening a question asks first, since that clears its
    /// answers. Jumping ahead goes straight there: it loses nothing (the open
    /// question is revealed first), and a prompt mid-show only slows the operator.
    func cueQuestPollStage(at index: Int) {
        let store = QuestPollSessionStore.shared
        guard let session = store.session, !store.isControlInFlight,
              let target = LivePollCue(index: index, questionCount: store.questionCount)
        else { return }
        guard let plan = LivePollCues.plan(
            phase: session.phase,
            questionIndex: session.questionIndex,
            questionCount: store.questionCount,
            to: target
        ) else { return }
        if plan.reopensQuestion {
            confirmQuestPollCue(
                title: "Reopen \(target.title)?",
                message: "Its earlier answers will be cleared.",
                action: "Reopen",
                plan: plan
            )
        } else {
            sendQuestPollCommands(plan.commands)
        }
    }

    private func confirmQuestPollCue(
        title: String,
        message: String,
        action: String,
        plan: LivePollCuePlan
    ) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: action, style: .default) { [weak self] _ in
            self?.sendQuestPollCommands(plan.commands)
        })
        present(alert, animated: true)
    }

    func sendQuestPollCommands(_ commands: [LivePollHostCommand]) {
        guard LivePollAccountStore.isSignedIn else { return }
        QuestPollSessionStore.shared.setControlInFlight(true)
        Task { @MainActor [weak self] in
            defer { QuestPollSessionStore.shared.setControlInFlight(false) }
            var remaining = commands
            while !remaining.isEmpty {
                guard let session = QuestPollSessionStore.shared.session else { return }
                do {
                    let updated = try await LivePollAccountStore.client().control(
                        joinCode: session.code,
                        command: remaining.removeFirst()
                    )
                    QuestPollSessionStore.shared.adopt(
                        updated,
                        membershipId: QuestPollSessionStore.shared.membershipId
                    )
                } catch {
                    self?.presentQuestPollError(
                        error,
                        fallback: "That didn’t go through. Check the connection and try again."
                    )
                    return
                }
            }
        }
    }
}
