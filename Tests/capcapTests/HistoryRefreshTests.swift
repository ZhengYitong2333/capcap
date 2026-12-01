import AppKit
import XCTest
@testable import capcap

@MainActor
final class HistoryRefreshTests: XCTestCase {
    func testBatchPersistsAndNotifiesOnceAndSharesSnapshotUntilMutation() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        for index in 0..<12 {
            let url = directory.appendingPathComponent("\(index).png")
            try Data([1]).write(to: url)
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: Double(1000 - index))], ofItemAtPath: url.path)
            XCTAssertTrue(HistoryManager.setFavorite(true, on: url))
        }
        let manager = HistoryManager(directoryURL: directory, observesPreferences: false, recordingDirectories: [])
        let first = manager.panelEntries()
        XCTAssertEqual(first.count, 12)
        let second = manager.panelEntries()
        first.withUnsafeBufferPointer { firstBuffer in
            second.withUnsafeBufferPointer { XCTAssertEqual(firstBuffer.baseAddress, $0.baseAddress) }
        }
        var notifications = 0
        let observer = NotificationCenter.default.addObserver(forName: .historyDidUpdate, object: nil, queue: .main) { _ in notifications += 1 }
        defer { NotificationCenter.default.removeObserver(observer) }
        manager.promoteCopiedEntriesIfNeeded([first[7], first[9], first[11]])
        let promoted = manager.panelEntries() // Drains the manager's serial queue, exercising no self-deadlock.
        let drained = expectation(description: "notifications drained")
        DispatchQueue.main.async { drained.fulfill() }
        await fulfillment(of: [drained], timeout: 2)
        XCTAssertEqual(notifications, 1)
        XCTAssertEqual(Array(promoted.prefix(3)).map(\.fileURL), [first[11], first[9], first[7]].map(\.fileURL))
        let promotionsURL = directory.appendingPathComponent(".copied-entry-promotions.plist")
        let data = try Data(contentsOf: promotionsURL)
        let values = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Double])
        XCTAssertEqual(values.count, 3)
        let modificationDate = try promotionsURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        manager.promoteCopiedEntriesIfNeeded(Array(promoted.prefix(6)))
        _ = manager.panelEntries()
        let noOpDrained = expectation(description: "no-op drained")
        DispatchQueue.main.async { noOpDrained.fulfill() }
        await fulfillment(of: [noOpDrained], timeout: 2)
        XCTAssertEqual(notifications, 1)
        XCTAssertEqual(try promotionsURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, modificationDate)
        let reopened = HistoryManager(directoryURL: directory, observesPreferences: false, recordingDirectories: [])
        XCTAssertEqual(reopened.panelEntries().map(\.fileURL), promoted.map(\.fileURL))
        XCTAssertTrue(HistoryManager.setFavorite(false, on: first[11].fileURL))
        let removed = expectation(description: "removed")
        manager.remove([first[11]]) { count, _, _ in XCTAssertEqual(count, 1); removed.fulfill() }
        await fulfillment(of: [removed], timeout: 2)
        let afterRemoval = manager.panelEntries()
        XCTAssertEqual(afterRemoval.count, 11)
        XCTAssertFalse(afterRemoval.contains { $0.fileURL == first[11].fileURL })
    }

    func testBurstReloadAndCloseReopenKeepOnlyOnePendingLoadAndDiscardOldResult() async throws {
        _ = NSApplication.shared
        let firstStarted = expectation(description: "first started")
        let secondStarted = expectation(description: "second started")
        let releaseFirst = DispatchSemaphore(value: 0)
        let releaseSecond = DispatchSemaphore(value: 0)
        let lock = NSLock()
        var callCount = 0
        let view = HistoryPanelContentView(presentation: .notch, filterState: HistoryFilterState(), entriesProvider: {
            let call = lock.withLock { callCount += 1; return callCount }
            if call == 1 { firstStarted.fulfill(); _ = releaseFirst.wait(timeout: .now() + 5) }
            if call == 2 { secondStarted.fulfill(); _ = releaseSecond.wait(timeout: .now() + 5) }
            return (0..<call).map { index in
                HistoryEntry(fileURL: URL(fileURLWithPath: "/tmp/refresh-\(call)-\(index).color"),
                             createdAt: .distantPast, kind: .color(hex: "#12AB34"), cloudURL: nil)
            }
        })
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 860, height: 295),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = view
        defer { view.setActive(false); releaseFirst.signal(); releaseSecond.signal(); _ = window }
        func collection(in view: NSView) -> NSCollectionView? {
            if let result = view as? NSCollectionView { return result }
            return view.subviews.lazy.compactMap { collection(in: $0) }.first
        }
        let collectionView = try XCTUnwrap(collection(in: view))
        view.setActive(true)
        await fulfillment(of: [firstStarted], timeout: 2)
        for _ in 0..<30 { NotificationCenter.default.post(name: .historyDidUpdate, object: nil) }
        view.setActive(false)
        view.setActive(true)
        releaseFirst.signal()
        await fulfillment(of: [secondStarted], timeout: 2)
        XCTAssertEqual(collectionView.numberOfItems(inSection: 0), 0, "Superseded result must not flash on screen")
        releaseSecond.signal()
        for _ in 0..<100 {
            if collectionView.numberOfItems(inSection: 0) == 2 { break }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(collectionView.numberOfItems(inSection: 0), 2)
        let count = lock.withLock { callCount }
        XCTAssertEqual(count, 2)
    }
}
