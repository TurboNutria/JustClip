import Foundation

/// Sort keys for pages, chosen so a reorder only rewrites the moved page.
///
/// Rewriting one record per move keeps CloudKit conflicts small when two devices
/// reorder at the same time. Keys are midpoints between neighbours; after many
/// inserts at the same spot the gap gets tiny, and `needsRebalance` says when to
/// renumber everything with ``rebalanced(count:)``.
public enum PageOrdering {
    public static let step: Double = 1024
    static let minimumGap: Double = 1e-6

    /// Key for a page appended after `last` (or the first page if `last` is nil).
    public static func key(after last: Double?) -> Double {
        (last ?? 0) + step
    }

    /// Key for a page placed between two neighbours. Either side may be nil (list edges).
    public static func key(between lower: Double?, and upper: Double?) -> Double {
        switch (lower, upper) {
        case (nil, nil): step
        case let (lower?, nil): lower + step
        case let (nil, upper?): upper - step
        case let (lower?, upper?): (lower + upper) / 2
        }
    }

    /// Pinned pages first, then the rest; each group keeps its sort-key order.
    public static func pinnedFirst(_ pages: [Page]) -> [Page] {
        pages.filter(\.isPinned) + pages.filter { !$0.isPinned }
    }

    public static func needsRebalance(_ sortedKeys: [Double]) -> Bool {
        zip(sortedKeys, sortedKeys.dropFirst()).contains { $1 - $0 < minimumGap }
    }

    public static func rebalanced(count: Int) -> [Double] {
        (0..<count).map { Double($0 + 1) * step }
    }
}
