import AppKit
import XCTest
@testable import capcap

final class HistoryPreviewCacheTests: XCTestCase {
    private func writePNG(_ url: URL, width: Int) throws {
        let rep = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width,
            pixelsHigh: 32, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.bitmapData?.initialize(repeating: 128, count: rep.bytesPerRow * rep.pixelsHigh)
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: url, options: .atomic)
    }

    private func preview(_ loader: HistoryImagePreviewLoader, _ url: URL) async -> HistoryImagePreview {
        await withCheckedContinuation { continuation in
            loader.load(url: url, pixelSize: 64) { continuation.resume(returning: $0) }
        }
    }

    func testReplacementDeletionAndFailedDecodeDoNotReuseOldPixels() async throws {
        let loader = HistoryImagePreviewLoader()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: url) }
        try writePNG(url, width: 100)
        let first = await preview(loader, url)
        XCTAssertEqual(first.pixelWidth, 100)
        XCTAssertNotNil(loader.cachedPreview(url: url, pixelSize: 64))
        try writePNG(url, width: 200)
        XCTAssertNil(loader.cachedPreview(url: url, pixelSize: 64))
        let replaced = await preview(loader, url)
        XCTAssertEqual(replaced.pixelWidth, 200)
        try FileManager.default.removeItem(at: url)
        XCTAssertNil(loader.cachedPreview(url: url, pixelSize: 64))
        let deleted = await preview(loader, url)
        XCTAssertNil(deleted.cgImage)
        try Data([0, 1, 2]).write(to: url)
        let failed = await preview(loader, url)
        XCTAssertNil(failed.cgImage)
        XCTAssertNil(loader.cachedPreview(url: url, pixelSize: 64))
        try writePNG(url, width: 300)
        let recovered = await preview(loader, url)
        XCTAssertEqual(recovered.pixelWidth, 300)
    }

    func testReplacementDuringDecodeRetriesOnceAndCancellationSuppressesCallback() async throws {
        let loader = HistoryImagePreviewLoader()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: url) }
        try writePNG(url, width: 100)
        var decodes = 0
        let result: HistoryImagePreview = await withCheckedContinuation { continuation in
            loader.load(url: url, pixelSize: 64, cachePrefix: "test", priority: .visible, producer: { url, size in
                decodes += 1
                let before = HistoryImagePreview.load(url: url, pixelSize: size)
                if decodes == 1 {
                    do { try self.writePNG(url, width: 200) }
                    catch { XCTFail("\(error)") }
                }
                return before
            }) { continuation.resume(returning: $0) }
        }
        XCTAssertEqual(decodes, 2)
        XCTAssertEqual(result.pixelWidth, 200)
        let started = expectation(description: "decode started")
        let completed = expectation(description: "cancelled callback")
        completed.isInverted = true
        let release = DispatchSemaphore(value: 0)
        let request = loader.load(url: url, pixelSize: 65, cachePrefix: "cancel", priority: .visible, producer: { url, size in
            started.fulfill()
            _ = release.wait(timeout: .now() + 2)
            return HistoryImagePreview.load(url: url, pixelSize: size)
        }) { _ in completed.fulfill() }
        await fulfillment(of: [started], timeout: 2)
        request.cancel()
        release.signal()
        await fulfillment(of: [completed], timeout: 0.1)
    }

    func testInPlaceRewriteWithPreservedSizeAndModificationDateInvalidatesCache() async throws {
        let loader = HistoryImagePreviewLoader()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: url) }
        try writePNG(url, width: 100)
        let originalDate = try url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate!
        _ = await preview(loader, url)
        XCTAssertNotNil(loader.cachedPreview(url: url, pixelSize: 64))
        let bytes = try Data(contentsOf: url)
        let handle = try FileHandle(forWritingTo: url)
        try handle.write(contentsOf: bytes)
        try handle.close()
        try FileManager.default.setAttributes([.modificationDate: originalDate], ofItemAtPath: url.path)
        XCTAssertNil(loader.cachedPreview(url: url, pixelSize: 64))
        let reloaded = await preview(loader, url)
        XCTAssertEqual(reloaded.pixelWidth, 100)
    }

    func testRepeatedReplacementStopsAfterOneRetryForSharedVideoPipeline() async throws {
        let loader = HistoryImagePreviewLoader()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: url) }
        try writePNG(url, width: 100)
        var decodes = 0
        let result: HistoryImagePreview = await withCheckedContinuation { continuation in
            loader.load(url: url, pixelSize: 64, cachePrefix: "video", priority: .visible, producer: { url, size in
                decodes += 1
                let old = HistoryImagePreview.load(url: url, pixelSize: size)
                do { try self.writePNG(url, width: 100 + decodes) }
                catch { XCTFail("\(error)") }
                return old
            }) { continuation.resume(returning: $0) }
        }
        XCTAssertEqual(decodes, 2)
        XCTAssertNil(result.cgImage)
        XCTAssertNil(loader.cachedVideoFrame(url: url, pixelSize: 64))
    }

    func testSameVersionRequestsShareOneDecode() async throws {
        let loader = HistoryImagePreviewLoader()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: url) }
        try writePNG(url, width: 100)
        let finished = expectation(description: "both requests finish")
        finished.expectedFulfillmentCount = 2
        let release = DispatchSemaphore(value: 0)
        var decodes = 0
        let producer: (URL, Int) -> HistoryImagePreview = { url, size in
            decodes += 1
            _ = release.wait(timeout: .now() + 2)
            return HistoryImagePreview.load(url: url, pixelSize: size)
        }
        for _ in 0..<2 {
            loader.load(url: url, pixelSize: 64, cachePrefix: "shared", priority: .visible, producer: producer) {
                XCTAssertEqual($0.pixelWidth, 100)
                finished.fulfill()
            }
        }
        release.signal()
        await fulfillment(of: [finished], timeout: 2)
        XCTAssertEqual(decodes, 1)
    }
}
