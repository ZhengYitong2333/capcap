import AppKit
import XCTest
@testable import capcap

@MainActor
final class HistoryClipboardCopyTests: XCTestCase {
    private let url = URL(fileURLWithPath: "/tmp/history-copy-test.png")
    private func output(_ value: UInt8) -> EncodedClipboardImageOutput {
        EncodedClipboardImageOutput(primary: EncodedImageOutput(data: Data([value]),
            fileExtension: "png", contentType: "image/png", pasteboardType: .png,
            pixelSize: CGSize(width: 1, height: 1)), tiffData: Data([value, value]))
    }

    func testLatestRequestWinsInEitherCompletionOrder() {
        for latestFirst in [false, true] {
            let board = NSPasteboard.withUniqueName()
            defer { board.releaseGlobally() }
            var callbacks: [(Result<EncodedClipboardImageOutput, Error>) -> Void] = []
            let coordinator = HistoryClipboardCopyCoordinator(pasteboard: board) { _, done in callbacks.append(done) }
            var outcomes: [Int: HistoryClipboardCopyCoordinator.Outcome] = [:]
            coordinator.copyImage(at: url) { outcomes[0] = $0 }
            coordinator.copyImage(at: url) { outcomes[1] = $0 }
            for index in latestFirst ? [1, 0] : [0, 1] { callbacks[index](.success(output(UInt8(index)))) }
            XCTAssertEqual(outcomes[0], .superseded)
            XCTAssertEqual(outcomes[1], .copied)
            XCTAssertEqual(board.data(forType: .png), Data([1]))
            XCTAssertEqual(board.data(forType: .tiff), Data([1, 1]))
        }
    }

    func testExternalCopyAndOtherHistoryActionsSupersedePendingImage() {
        for externalCopy in [true, false] {
            let board = NSPasteboard.withUniqueName()
            defer { board.releaseGlobally() }
            board.setString("keep", forType: .string)
            var callback: ((Result<EncodedClipboardImageOutput, Error>) -> Void)?
            let coordinator = HistoryClipboardCopyCoordinator(pasteboard: board) { _, done in callback = done }
            var outcome: HistoryClipboardCopyCoordinator.Outcome?
            coordinator.copyImage(at: url) { outcome = $0 }
            if externalCopy { board.clearContents(); board.setString("new", forType: .string) }
            else { coordinator.begin() }
            callback?(.success(output(1)))
            XCTAssertEqual(outcome, .superseded)
            XCTAssertEqual(board.string(forType: .string), externalCopy ? "new" : "keep")
        }
    }

    func testEncodingFailurePreservesClipboard() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.setString("keep", forType: .string)
        let coordinator = HistoryClipboardCopyCoordinator(pasteboard: board) { _, done in
            done(.failure(NSError(domain: "fixture", code: 1)))
        }
        var outcome: HistoryClipboardCopyCoordinator.Outcome?
        coordinator.copyImage(at: url) { outcome = $0 }
        XCTAssertEqual(outcome, .failed)
        XCTAssertEqual(board.string(forType: .string), "keep")
    }

    func testURLCopyEncodesFullResolutionPNGAndTIFFWithoutBlockingMainQueue() async throws {
        for (width, height) in [(3840, 2160), (800, 12000)] {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
            defer { try? FileManager.default.removeItem(at: file) }
            let rep = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width,
                pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            rep.bitmapData?.initialize(repeating: 128, count: rep.bytesPerRow * rep.pixelsHigh)
            try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: file)
            let done = expectation(description: "URL encoded")
            var heartbeat = false
            let start = CFAbsoluteTimeGetCurrent()
            DispatchQueue.main.async { heartbeat = true }
            ImageOutputEncoder.encodeClipboardAsync(fileURL: file) { result in
                XCTAssertTrue(Thread.isMainThread)
                XCTAssertTrue(heartbeat)
                do {
                    let output = try result.get()
                    for data in [output.primary.data, try XCTUnwrap(output.tiffData)] {
                        let decoded = try XCTUnwrap(NSBitmapImageRep(data: data))
                        XCTAssertEqual(decoded.pixelsWide, width)
                        XCTAssertEqual(decoded.pixelsHigh, height)
                        XCTAssertEqual(try XCTUnwrap(decoded.colorAt(x: 0, y: 0)).alphaComponent, 128.0 / 255, accuracy: 0.01)
                    }
                } catch { XCTFail("\(error)") }
                done.fulfill()
            }
            let returnMS = (CFAbsoluteTimeGetCurrent() - start) * 1000
            print("History URL copy \(width)x\(height): main-thread submission \(returnMS) ms")
            await fulfillment(of: [done], timeout: 10)
        }
    }

    func testBrokenFileFailsAsynchronously() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: file) }
        try Data([0, 1]).write(to: file)
        let done = expectation(description: "broken image rejected")
        ImageOutputEncoder.encodeClipboardAsync(fileURL: file) { result in
            XCTAssertTrue(Thread.isMainThread)
            if case .success = result { XCTFail("Corrupt image accepted") }
            done.fulfill()
        }
        await fulfillment(of: [done], timeout: 2)
    }
}
