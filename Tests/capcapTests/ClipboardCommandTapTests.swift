import AppKit
import XCTest
@testable import capcap

@MainActor
final class ClipboardCommandTapTests: XCTestCase {
    func testCopyRequiresAnUnaccompaniedPressAndReleaseInEditor() throws {
        var editorReady = false
        var copies = 0
        let monitor = KeyMonitor(onTrigger: { _ in }, onCountdownTrigger: {},
                                 canCopyOnCommandTap: { editorReady },
                                 onCommandTap: { copies += 1 }, isMouseButtonDown: { false }, monitorEvents: false)
        let event = try XCTUnwrap(CGEvent(source: nil))
        func send(_ type: CGEventType, _ flags: CGEventFlags = []) {
            event.flags = flags
            monitor.handleTappedEvent(type: type, event: event)
        }

        send(.flagsChanged, .maskCommand)
        editorReady = true
        send(.flagsChanged)
        XCTAssertEqual(copies, 0)

        for interruption in [CGEventType.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown,
                             .scrollWheel, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged] {
            send(.flagsChanged, .maskCommand)
            send(interruption, .maskCommand)
            send(.flagsChanged)
            XCTAssertEqual(copies, 0)
        }

        send(.flagsChanged, .maskCommand)
        send(.flagsChanged, [.maskCommand, .maskAlternate])
        send(.flagsChanged, .maskCommand)
        send(.flagsChanged)
        XCTAssertEqual(copies, 0)

        send(.flagsChanged, .maskCommand)
        XCTAssertEqual(copies, 0)
        send(.flagsChanged)
        XCTAssertEqual(copies, 1)
    }
    func testHeldMouseDisabledMonitorAndChangedEditorCancelCopy() throws {
        var mouseDown = true
        var editorReady = true
        var copies = 0
        let monitor = KeyMonitor(onTrigger: { _ in }, onCountdownTrigger: {},
                                 canCopyOnCommandTap: { editorReady }, onCommandTap: { copies += 1 },
                                 isMouseButtonDown: { mouseDown }, monitorEvents: false)
        let event = try XCTUnwrap(CGEvent(source: nil))
        func flags(_ flags: CGEventFlags) {
            event.flags = flags
            monitor.handleTappedEvent(type: .flagsChanged, event: event)
        }
        flags(.maskCommand)
        mouseDown = false
        flags([])
        XCTAssertEqual(copies, 0)
        flags(.maskCommand)
        monitor.isEnabled = false
        monitor.isEnabled = true
        flags([])
        XCTAssertEqual(copies, 0)
        flags(.maskCommand)
        editorReady = false
        flags([])
        XCTAssertEqual(copies, 0)
        editorReady = true
        flags(.maskCommand)
        monitor.handleTappedEvent(type: .tapDisabledByTimeout, event: event)
        flags([])
        XCTAssertEqual(copies, 0)
        flags(.maskCommand)
        flags([])
        XCTAssertEqual(copies, 1)
    }

    func testDoubleCommandScreenshotRespectsEnabledSetting() async throws {
        let screenshot = expectation(description: "double Command screenshot")
        var copies = 0
        var triggers = 0
        let monitor = KeyMonitor(onTrigger: { _ in triggers += 1; screenshot.fulfill() },
                                 onCountdownTrigger: {}, canCopyOnCommandTap: { false },
                                 onCommandTap: { copies += 1 }, monitorEvents: false)
        let event = try XCTUnwrap(CGEvent(source: nil))
        func flags(_ flags: CGEventFlags, at time: UInt64) {
            event.flags = flags
            event.timestamp = time
            monitor.handleTappedEvent(type: .flagsChanged, event: event)
        }
        flags(.maskCommand, at: 10_000_000_000)
        flags([], at: 10_010_000_000)
        flags(.maskCommand, at: 10_020_000_000)
        await fulfillment(of: [screenshot], timeout: 1)
        flags([], at: 10_030_000_000)
        monitor.isRegularDoubleTapEnabled = false
        flags(.maskCommand, at: 20_000_000_000)
        flags([], at: 20_010_000_000)
        flags(.maskCommand, at: 20_020_000_000)
        flags([], at: 20_030_000_000)
        XCTAssertEqual(triggers, 1)
        XCTAssertEqual(copies, 0)
    }

}
