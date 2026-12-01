import Foundation

enum HistoryCopyPromotionPolicy {
    static let firstPageItemCount = 6

    static func promotionDate(
        afterCopying entry: HistoryEntry,
        in orderedEntries: [HistoryEntry],
        promotedAtByPath: [String: Date],
        now: Date = Date()
    ) -> Date? {
        let copiedKey = key(for: entry)
        guard let copiedIndex = orderedEntries.firstIndex(where: { key(for: $0) == copiedKey }),
              copiedIndex >= firstPageItemCount else {
            return nil
        }

        let newestSortDate = orderedEntries.reduce(Date.distantPast) { newestDate, candidate in
            max(newestDate, sortDate(for: candidate, promotedAtByPath: promotedAtByPath))
        }
        return max(now, newestSortDate.addingTimeInterval(0.001))
    }

    struct BatchResult {
        let orderedEntries: [HistoryEntry]
        let promotions: [String: Date]
        let changed: Bool
    }

    /// Matches sequential copies, including entries shifted out of the first six
    /// by an earlier copy in this batch, without sorting after every item.
    static func promoting(
        _ copiedEntries: [HistoryEntry],
        in orderedEntries: [HistoryEntry],
        promotedAtByPath: [String: Date],
        now: Date = Date()
    ) -> BatchResult {
        var ordered = orderedEntries
        var promotions = promotedAtByPath
        var changed = false
        var newestDate = ordered.first.map { sortDate(for: $0, promotedAtByPath: promotions) } ?? .distantPast
        for copied in copiedEntries {
            let copiedKey = key(for: copied)
            guard let index = ordered.firstIndex(where: { key(for: $0) == copiedKey }),
                  index >= firstPageItemCount else { continue }
            newestDate = max(now, newestDate.addingTimeInterval(0.001))
            promotions[copiedKey] = newestDate
            ordered.insert(ordered.remove(at: index), at: 0)
            changed = true
        }
        return BatchResult(orderedEntries: ordered, promotions: promotions, changed: changed)
    }

    static func orderedEntries(
        _ entries: [HistoryEntry],
        promotedAtByPath: [String: Date]
    ) -> [HistoryEntry] {
        entries.sorted { lhs, rhs in
            let lhsSortDate = sortDate(for: lhs, promotedAtByPath: promotedAtByPath)
            let rhsSortDate = sortDate(for: rhs, promotedAtByPath: promotedAtByPath)
            if lhsSortDate != rhsSortDate {
                return lhsSortDate > rhsSortDate
            }
            if lhs.createdAt != rhs.createdAt {
                return lhs.createdAt > rhs.createdAt
            }
            return key(for: lhs) < key(for: rhs)
        }
    }

    static func key(for entry: HistoryEntry) -> String {
        entry.fileURL.standardizedFileURL.path
    }

    private static func sortDate(
        for entry: HistoryEntry,
        promotedAtByPath: [String: Date]
    ) -> Date {
        max(entry.createdAt, promotedAtByPath[key(for: entry)] ?? .distantPast)
    }
}
