import AppKit
import XCTest
@testable import capcap

@MainActor
final class HistorySearchInteractionTests: XCTestCase {
    private func descendants(_ view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap(descendants)
    }

    func testSearchTakesKeyboardFocusFromAnotherPanel() async throws {
        _ = NSApplication.shared
        let previousKeyWindow = NSApp.keyWindow
        let view = HistoryPanelContentView(presentation: .notch, filterState: HistoryFilterState(), entriesProvider: { [] })
        let panel = HistoryFloatingPanel(contentRect: NSRect(x: 100, y: 100, width: 640, height: 295),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = view
        panel.orderFrontRegardless()
        view.setActive(true)
        let other = HistoryFloatingPanel(contentRect: NSRect(x: 100, y: 100, width: 100, height: 100),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        other.makeKeyAndOrderFront(nil)
        defer {
            view.setActive(false)
            panel.orderOut(nil)
            other.orderOut(nil)
            previousKeyWindow?.makeKey()
        }
        XCTAssertTrue(other.isKeyWindow)
        NSApp.deactivate()
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertFalse(NSApp.isActive, "Reproduce search opened from a background menu-bar app")
        let open = try XCTUnwrap(descendants(view).compactMap { $0 as? NSControl }.first { $0.accessibilityLabel() == L10n.historyPanelSearchAction })
        XCTAssertTrue(open.accessibilityPerformPress())
        try await Task.sleep(nanoseconds: 300_000_000)
        let field = try XCTUnwrap(descendants(view).compactMap { $0 as? NSTextField }.first { $0.isEditable })
        XCTAssertTrue(NSApp.isActive, "Explicit search must activate the menu-bar app to receive keyboard input")
        XCTAssertTrue(panel.isKeyWindow, "Opening search must take keyboard focus from another capcap panel")
        let editor = try XCTUnwrap(field.currentEditor() as? NSTextView)
        XCTAssertTrue(panel.firstResponder === editor)
        XCTAssertTrue(view.isEditingSearch)
        editor.insertText("键盘输入", replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertEqual(field.stringValue, "键盘输入")
    }

    func testVisibleSearchFiltersClearsSwitchesCategoryAndClosesAtBothWidths() async throws {
        _ = NSApplication.shared
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let textURL = directory.appendingPathComponent("text.txt")
        try "中文剪贴板 https://example.com/report".write(to: textURL, atomically: true, encoding: .utf8)
        let entries = [
            HistoryEntry(fileURL: textURL, createdAt: Date(), kind: .text(HistoryTextContent(fileURL: textURL)), cloudURL: nil),
            HistoryEntry(fileURL: directory.appendingPathComponent("blue.color"), createdAt: Date(), kind: .color(hex: "#112233"), cloudURL: nil),
            HistoryEntry(fileURL: directory.appendingPathComponent("file.fileref"), createdAt: Date(),
                         kind: .files(HistoryFileReferences(references: [.init(url: directory.appendingPathComponent("report.pdf"))])), cloudURL: nil)
        ]
        for width: CGFloat in [640, 1400] {
            let view = HistoryPanelContentView(presentation: .notch, filterState: HistoryFilterState(), entriesProvider: { entries })
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: 295),
                                  styleMask: .borderless, backing: .buffered, defer: false)
            window.contentView = view
            view.setActive(true)
            defer { view.setActive(false); _ = window }
            let collection = try XCTUnwrap(descendants(view).compactMap { $0 as? NSCollectionView }.first)
            func waitFor(_ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
                for _ in 0..<150 {
                    if condition() { return }
                    try await Task.sleep(nanoseconds: 10_000_000)
                }
                XCTFail("Search UI did not reach expected state", file: file, line: line)
            }
            try await waitFor { collection.numberOfItems(inSection: 0) == 3 }
            let open = try XCTUnwrap(descendants(view).compactMap { $0 as? NSControl }.first { $0.accessibilityLabel() == L10n.historyPanelSearchAction })
            XCTAssertFalse(open.isHiddenOrHasHiddenAncestor)
            view.layoutSubtreeIfNeeded()
            XCTAssertTrue(view.bounds.contains(open.convert(open.bounds, to: view)))
            XCTAssertTrue(open.accessibilityPerformPress())
            let field = try XCTUnwrap(descendants(view).compactMap { $0 as? NSTextField }.first { $0.isEditable })
            let clear = try XCTUnwrap(descendants(view).compactMap { $0 as? NSControl }.first { $0.accessibilityLabel() == L10n.historyPanelClearSearch })
            let close = try XCTUnwrap(descendants(view).compactMap { $0 as? NSControl }.first { $0.accessibilityLabel() == L10n.historyPanelCloseSearch })
            try await waitFor { !field.isHiddenOrHasHiddenAncestor && open.isHiddenOrHasHiddenAncestor }
            view.layoutSubtreeIfNeeded()
            XCTAssertTrue(view.bounds.contains(field.convert(field.bounds, to: view)))
            XCTAssertTrue(view.bounds.contains(close.convert(close.bounds, to: view)))
            func search(_ query: String) {
                field.stringValue = query
                field.delegate?.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: field))
            }
            search("report")
            try await waitFor { collection.numberOfItems(inSection: 0) == 2 }
            view.selectFilter(.text)
            try await waitFor { collection.numberOfItems(inSection: 0) == 1 }
            XCTAssertEqual(field.stringValue, "report")
            search("不存在")
            try await waitFor { collection.numberOfItems(inSection: 0) == 0 }
            XCTAssertTrue(descendants(view).compactMap { $0 as? NSTextField }.contains { $0.stringValue == L10n.historyPanelSearchNoResults && !$0.isHiddenOrHasHiddenAncestor })
            XCTAssertTrue(clear.accessibilityPerformPress())
            try await waitFor { collection.numberOfItems(inSection: 0) == 1 }
            XCTAssertEqual(field.stringValue, "")
            view.selectFilter(.all)
            try await waitFor { collection.numberOfItems(inSection: 0) == 3 }
            search("112233")
            search("report")
            try await waitFor { collection.numberOfItems(inSection: 0) == 2 }
            XCTAssertEqual(field.stringValue, "report")
            XCTAssertTrue(close.accessibilityPerformPress())
            try await waitFor { collection.numberOfItems(inSection: 0) == 3 && !open.isHiddenOrHasHiddenAncestor && field.isHiddenOrHasHiddenAncestor }
            XCTAssertTrue(field.isHiddenOrHasHiddenAncestor)
            XCTAssertTrue(open.accessibilityPerformPress())
            view.setActive(false)
            view.setActive(true)
            XCTAssertEqual(field.stringValue, "")
            try await waitFor { !open.isHiddenOrHasHiddenAncestor && collection.numberOfItems(inSection: 0) == 3 }
        }
    }
}
