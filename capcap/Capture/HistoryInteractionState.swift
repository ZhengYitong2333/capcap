import AppKit

/// Cancel the copy on the second press, but wait for a primary click on the
/// same image before pinning. A drag or a card control can still take over.
final class HistoryImageClickHandler {
    private let clipboard: HistoryClipboardCopyCoordinator
    private var pending: (url: URL, copy: DispatchWorkItem)?
    private var doubleClickURL: URL?

    init(clipboard: HistoryClipboardCopyCoordinator = .shared) {
        self.clipboard = clipboard
    }

    var isWaitingForSecondClick: Bool { pending != nil }

    func mouseDown(clickCount: Int) {
        let firstURL = pending?.url
        cancel()
        if clickCount == 2 { doubleClickURL = firstURL }
    }

    func cancel() {
        pending?.copy.cancel()
        pending = nil
        doubleClickURL = nil
    }

    func click(on url: URL, copy: @escaping () -> Void, pin: () -> Void) {
        let isDoubleClick = doubleClickURL == url
        cancel()
        if isDoubleClick {
            pin()
            return
        }

        let attempt = clipboard.begin()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pending = nil
            guard self.clipboard.isCurrent(attempt) else { return }
            copy()
        }
        pending = (url, work)
        DispatchQueue.main.asyncAfter(deadline: .now() + NSEvent.doubleClickInterval, execute: work)
    }
}

/// Shared category selection; scroll positions are deliberately not retained.
final class HistoryFilterState {
    static let shared = HistoryFilterState()
    static let didChange = Notification.Name("HistoryFilterStateDidChange")
    private(set) var selectedFilter: HistoryPanelFilter = .all
    private var latestAddedFilter: HistoryPanelFilter?

    func noteAddition(_ filter: HistoryPanelFilter) {
        latestAddedFilter = filter
    }

    /// Every opening starts at the newest content on all screens.
    @discardableResult
    func prepareForOpening(source: AnyObject) -> Bool {
        let hasAddition = latestAddedFilter != nil
        if let filter = latestAddedFilter {
            selectedFilter = filter
            latestAddedFilter = nil
        }
        notify(source: source)
        return hasAddition
    }

    func select(_ filter: HistoryPanelFilter, source: AnyObject) {
        guard selectedFilter != filter else { return }
        selectedFilter = filter
        notify(source: source)
    }

    private func notify(source: AnyObject) {
        NotificationCenter.default.post(name: Self.didChange, object: self, userInfo: ["source": source])
    }
}

struct HistoryPreviewSchedule: Equatable {
    let range: ClosedRange<Int>?
    let forward: Bool
    let pixelSize: Int
    let generation: Int
}

struct HistoryPreviewLoadGate {
    private var previous: HistoryPreviewSchedule?

    mutating func reset() { previous = nil }

    mutating func update(_ next: HistoryPreviewSchedule, force: Bool) -> (visible: Bool, prefetch: Bool) {
        let visible = force || previous?.range != next.range || previous?.pixelSize != next.pixelSize
            || previous?.generation != next.generation
        let prefetch = force || previous != next
        previous = next
        return (visible, prefetch)
    }
}

enum HistorySamplingPolicy {
    static func interval(hasPanels: Bool, hoverEnabled: Bool, active: Bool,
                         nearEntry: Bool, suspended: Bool) -> TimeInterval? {
        guard hasPanels, !suspended, hoverEnabled || active else { return nil }
        return active || nearEntry ? 0.035 : 0.1
    }
}
