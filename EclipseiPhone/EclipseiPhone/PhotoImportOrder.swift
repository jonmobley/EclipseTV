//
//  PhotoImportOrder.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

/// Releases stills in the order they were picked, each as soon as every earlier
/// one has finished, so items can appear while the rest are still downloading.
struct PhotoImportOrder<Element> {
    private var expected: [Int]
    private var finished: [Int: Element?] = [:]

    /// - Parameter indexes: Pick positions, in pick order.
    init(indexes: [Int]) {
        expected = indexes
    }

    /// Records one finished pick (nil when it failed) and returns what can be added now.
    mutating func finish(_ index: Int, with element: Element?) -> [Element] {
        finished[index] = element
        var ready: [Element] = []
        while let next = expected.first, let result = finished.removeValue(forKey: next) {
            expected.removeFirst()
            if let result { ready.append(result) }
        }
        return ready
    }

    /// What is still held behind a pick that never ran (a cancelled batch).
    mutating func drain() -> [Element] {
        let rest = expected.compactMap { finished[$0] ?? nil }
        expected = []
        finished = [:]
        return rest
    }
}
