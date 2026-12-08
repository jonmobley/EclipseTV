//
//  QuestPollSessionStore.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation
import LivePollKit

/// In-memory host session for a Live Poll card (not persisted across launch).
@MainActor
final class QuestPollSessionStore {
    static let shared = QuestPollSessionStore()

    static let didChangeNotification = Notification.Name(
        "QuestPollSessionStore.didChange"
    )

    /// Posted when only the Controls sheet has something new to show: the
    /// QR button's label, the Screen menu's ticks, the time left, results,
    /// or a tap being on its way. The Show page ignores it.
    static let controlsDidChangeNotification = Notification.Name(
        "QuestPollSessionStore.controlsDidChange"
    )

    private(set) var session: LivePollSession?
    /// ShowLivePoll.id owning the live room, when started from a card.
    private(set) var membershipId: UUID?
    /// Deck length from the card, picker, or session payload.
    private(set) var questionCount = 1
    /// True while a ribbon cue is sending host commands.
    private(set) var isControlInFlight = false
    /// Membership whose Practice preview is in the hero (no room).
    private(set) var practiceMembershipId: UUID?
    /// Deck for the Practice preview, base64url JSON for the page fragment.
    private(set) var practiceDeckFragment: String?
    /// Practice cue (0 Join, then Question / Results), driven by the ribbon.
    private(set) var practiceCueIndex = 0
    /// Last store mutation that posted `didChangeNotification`.
    private(set) var lastChange: QuestPollSessionChange = .session

    /// Replaces the active room after create or control.
    @discardableResult
    func adopt(
        _ session: LivePollSession,
        questionCount: Int? = nil,
        membershipId: UUID? = nil
    ) -> QuestPollSessionChange {
        let before = snapshot
        self.session = Self.keepingQAQuestions(of: self.session, in: session)
        if let membershipId {
            self.membershipId = membershipId
        }
        practiceMembershipId = nil
        practiceDeckFragment = nil
        practiceCueIndex = 0
        // The room knows its real length; a card's cached count can be stale
        // after the poll was edited on polls.eclipseapp.com.
        if session.questionCount > 0 {
            self.questionCount = session.questionCount
        } else if let questionCount {
            self.questionCount = max(questionCount, 1)
        }
        return commitChange(from: before)
    }

    /// `incoming`, keeping the Q&A question list from `current` when the
    /// incoming snapshot left it out (tap replies and the active-room lookup
    /// carry only the featured question and count; the list comes with
    /// `inbox=1` refreshes). Without this the list blanked after every tap.
    static func keepingQAQuestions(
        of current: LivePollSession?,
        in incoming: LivePollSession
    ) -> LivePollSession {
        guard incoming.mode == .qa,
              var qa = incoming.qa, qa.questions == nil,
              let current, current.code == incoming.code,
              let kept = current.qa?.questions
        else { return incoming }
        qa.questions = kept
        var merged = incoming
        merged.qa = qa
        return merged
    }

    /// Marks a card as practicing in the hero without a Live Poll room.
    ///
    /// - Parameters:
    ///   - id: Card to rehearse, or nil to stop.
    ///   - deckFragment: The deck the preview page renders (see
    ///     `QuestPollConfig.practiceFragment`).
    ///   - questionCount: Deck length for the ribbon.
    @discardableResult
    func setPracticeMembershipId(
        _ id: UUID?,
        deckFragment: String? = nil,
        questionCount: Int? = nil
    ) -> QuestPollSessionChange {
        let before = snapshot
        practiceMembershipId = id
        practiceDeckFragment = id == nil ? nil : deckFragment
        practiceCueIndex = 0
        if id != nil, session == nil, let questionCount {
            self.questionCount = max(questionCount, 1)
        }
        return commitChange(from: before)
    }

    /// Moves the Practice preview to a ribbon cue.
    @discardableResult
    func setPracticeCue(_ index: Int) -> QuestPollSessionChange {
        guard practiceMembershipId != nil else { return .none }
        let before = snapshot
        practiceCueIndex = max(0, min(index, 2 * questionCount))
        return commitChange(from: before)
    }

    /// Clears the room when the operator signs out, ends, or removes the card.
    @discardableResult
    func clear() -> QuestPollSessionChange {
        let before = snapshot
        session = nil
        membershipId = nil
        practiceMembershipId = nil
        practiceDeckFragment = nil
        practiceCueIndex = 0
        seenQAQuestionIds = []
        announcedQAQuestionIds = []
        questionCount = 1
        isControlInFlight = false
        return commitChange(from: before)
    }

    /// Marks a host-control round-trip so ribbon taps do not stack.
    func setControlInFlight(_ inFlight: Bool) {
        guard isControlInFlight != inFlight else { return }
        isControlInFlight = inFlight
        // Controls greys its buttons while a tap is on its way.
        NotificationCenter.default.post(name: Self.controlsDidChangeNotification, object: nil)
    }

    /// Ribbon index for the current room, or 0 when idle.
    var ribbonIndex: Int {
        guard let session else { return 0 }
        return QuestPollRibbon.currentIndex(
            phase: session.phase,
            questionIndex: session.questionIndex,
            questionCount: questionCount
        )
    }

    /// Join / Question/Results thumbs for the current deck.
    var ribbonItems: [QuestPollRibbonItem] {
        QuestPollRibbon.items(questionCount: questionCount)
    }

    /// Q&A question ids the operator has seen in the question list.
    private(set) var seenQAQuestionIds: Set<String> = []

    /// New Q&A questions not yet seen in the question list.
    var unseenQACount: Int {
        (session?.qa?.questions ?? []).filter {
            $0.status == .new && !seenQAQuestionIds.contains($0.id)
        }.count
    }

    /// Q&A questions already announced with a toast while the list was closed.
    private(set) var announcedQAQuestionIds: Set<String> = []

    /// New, unseen questions not announced yet, oldest first; marks them
    /// announced so each question alerts the host once.
    func takeUnannouncedQAQuestions() -> [LivePollQAQuestion] {
        guard session?.mode == .qa else { return [] }
        let fresh = (session?.qa?.questions ?? [])
            .filter {
                $0.status == .new
                    && !seenQAQuestionIds.contains($0.id)
                    && !announcedQAQuestionIds.contains($0.id)
            }
            .sorted { $0.askedAt < $1.askedAt }
        announcedQAQuestionIds.formUnion(fresh.map(\.id))
        return fresh
    }

    /// Toast wording for newly arrived questions, or nil for none.
    static func newQuestionsAnnouncement(_ questions: [LivePollQAQuestion]) -> String? {
        switch questions.count {
        case 0: return nil
        case 1:
            let text = questions[0].text
            let short = text.count > 60 ? String(text.prefix(57)) + "…" : text
            return "New question: “\(short)”"
        default: return "\(questions.count) new questions"
        }
    }

    /// Marks every current Q&A question as seen (question list on screen).
    func markQAQuestionsSeen() {
        let ids = Set((session?.qa?.questions ?? []).map(\.id))
        guard !ids.isSubset(of: seenQAQuestionIds) else { return }
        seenQAQuestionIds.formUnion(ids)
        // Only the card's "N new" caption changes.
        lastChange = .tile
        NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
    }

    /// Tile secondary line: join code and live response count.
    ///
    /// Q&A says "Active" instead of the code: the room keeps taking questions
    /// while it is off screen (people may join from a printed or shared QR),
    /// and the owner wants the code characters kept off the tile (2026-11-23).
    var tileSubtitle: String? {
        guard let session else { return nil }
        if session.mode == .qa {
            let unseen = unseenQACount
            return unseen > 0 ? "Active · \(unseen) new" : "Active"
        }
        let votes = session.answeredCount
        if votes > 0 {
            return "\(session.code) · \(votes) response\(votes == 1 ? "" : "s")"
        }
        return session.code
    }

    /// Current session fields used to classify UI updates.
    var snapshot: QuestPollSessionSnapshot {
        QuestPollSessionSnapshot(
            session: session,
            membershipId: membershipId,
            questionCount: questionCount,
            practiceMembershipId: practiceMembershipId,
            practiceCueIndex: practiceCueIndex
        )
    }

    private func commitChange(
        from before: QuestPollSessionSnapshot
    ) -> QuestPollSessionChange {
        let change = QuestPollSessionChange.classify(from: before, to: snapshot)
        guard change != .none else {
            // Nothing for the Show page, but Controls may show it (QR
            // label, Screen ticks, time left, results).
            if QuestPollSessionChange.controlsChanged(from: before, to: snapshot) {
                NotificationCenter.default.post(
                    name: Self.controlsDidChangeNotification, object: nil
                )
            }
            return .none
        }
        lastChange = change
        NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
        return change
    }
}
