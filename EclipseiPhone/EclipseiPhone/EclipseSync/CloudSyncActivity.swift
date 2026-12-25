//
//  CloudSyncActivity.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation

/// Whether content is arriving from iCloud right now (a Show from the Mac or another
/// phone, its pictures and videos), for the header's syncing icon.
///
/// Uploads are deliberately not counted.
@MainActor
final class CloudSyncActivity {

    static let shared = CloudSyncActivity()

    nonisolated static let didChangeNotification =
        Notification.Name("CloudSyncActivity.didChange")

    /// What is bringing content in. Each is counted, since several can overlap.
    enum Work: Hashable {
        /// The private and shared engines checking for and fetching changes.
        case privateFetch, sharedFetch
        /// Copying a fetched file into the library.
        case fileCopy
        /// A download the user asked for.
        case download
    }

    /// True while the icon should show.
    private(set) var isSyncing = false

    /// Most checks find nothing and end at once; those never show the icon.
    private let showDelay: TimeInterval
    /// Once shown it stays this long, so it never just flickers.
    private let minimumVisible: TimeInterval
    private var counts: [Work: Int] = [:]
    private var shownAt: Date?
    private var pending: Task<Void, Never>?

    init(showDelay: TimeInterval = 0.7, minimumVisible: TimeInterval = 1.5) {
        self.showDelay = showDelay
        self.minimumVisible = minimumVisible
    }

    func begin(_ work: Work) {
        let wasIdle = counts.isEmpty
        counts[work, default: 0] += 1
        guard wasIdle else { return }
        // Work resumed while the icon was on its way out: keep it.
        pending?.cancel()
        pending = nil
        guard !isSyncing else { return }
        schedule(after: showDelay) { $0.setSyncing(true) }
    }

    func end(_ work: Work) {
        guard let count = counts[work] else { return }
        counts[work] = count > 1 ? count - 1 : nil
        if counts.isEmpty { settle() }
    }

    /// Forgets everything, for an engine torn down mid-fetch (account change).
    func reset() {
        counts = [:]
        settle()
    }

    private func settle() {
        pending?.cancel()
        pending = nil
        guard isSyncing else { return }
        let shownFor = shownAt.map { Date().timeIntervalSince($0) } ?? minimumVisible
        schedule(after: max(0, minimumVisible - shownFor)) { $0.setSyncing(false) }
    }

    private func schedule(
        after delay: TimeInterval,
        _ action: @escaping @MainActor (CloudSyncActivity) -> Void
    ) {
        pending = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            action(self)
        }
    }

    private func setSyncing(_ syncing: Bool) {
        pending = nil
        guard isSyncing != syncing else { return }
        isSyncing = syncing
        shownAt = syncing ? Date() : nil
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }
}
