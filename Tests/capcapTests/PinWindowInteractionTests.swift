import AppKit
import XCTest
@testable import capcap

@MainActor
final class PinWindowInteractionTests: XCTestCase {
    func testPinRoundsOnlyTheDisplayAndKeepsTheRadiusWhenResized() throws {
        let image = try Self.makeImage(edgeAlpha: 255)
        let view = PinContentView(frame: NSRect(x: 0, y: 0, width: 320, height: 180))
        view.image = image
        let layer = try XCTUnwrap(view.layer)
        XCTAssertTrue(layer.masksToBounds)
        let radius = layer.cornerRadius
        XCTAssertGreaterThan(radius, 0)
        view.setFrameSize(NSSize(width: 640, height: 360))
        view.layoutSubtreeIfNeeded()
        XCTAssertEqual(layer.cornerRadius, radius)
        XCTAssertTrue(view.image === image)
        let bitmap = try XCTUnwrap(view.image?.bitmapImageRepPreservingBacking())
        XCTAssertEqual(bitmap.colorAt(x: 0, y: 0)?.alphaComponent, 1)
    }

    func testImagePinAcceptsActivationMouseDown() {
        let view = PinContentView(frame: NSRect(x: 0, y: 0, width: 320, height: 180))

        XCTAssertTrue(view.acceptsFirstMouse(for: nil))
    }

    func testTransparentImagePinDoesNotAddASecondWindowShadow() throws {
        let image = try Self.makeImage(edgeAlpha: 0)

        XCTAssertFalse(PinLauncher.shouldUseSystemWindowShadow(for: image))
    }

    func testOpaqueImagePinKeepsSystemWindowShadow() throws {
        let image = try Self.makeImage(edgeAlpha: 255)

        XCTAssertTrue(PinLauncher.shouldUseSystemWindowShadow(for: image))
    }

    func testPinImageScalingKeepsTheFullAspectRatioAtLargeZoomLevels() {
        let baseSize = NSSize(width: 1_200, height: 800)

        let scaledSize = PinImageLayout.scaledSize(baseSize: baseSize, scale: 3.5)

        XCTAssertEqual(scaledSize.width, 4_200, accuracy: 0.001)
        XCTAssertEqual(scaledSize.height, 2_800, accuracy: 0.001)
        XCTAssertEqual(
            scaledSize.width / scaledSize.height,
            baseSize.width / baseSize.height,
            accuracy: 0.000_001
        )
    }

    func testPinImageScalingKeepsExtremeAspectRatios() {
        let baseSize = NSSize(width: 1, height: 100)

        let scaledSize = PinImageLayout.scaledSize(baseSize: baseSize, scale: 0.25)

        XCTAssertEqual(scaledSize.width, 0.25, accuracy: 0.001)
        XCTAssertEqual(scaledSize.height, 25, accuracy: 0.001)
        XCTAssertEqual(
            scaledSize.width / scaledSize.height,
            baseSize.width / baseSize.height,
            accuracy: 0.000_001
        )
    }

    func testPinImageFocusedZoomKeepsTheSameImagePointUnderThePointer() {
        let currentFrame = NSRect(x: 120, y: 240, width: 400, height: 200)
        let focus = NSPoint(x: 0.25, y: 0.75)

        let resizedFrame = PinImageLayout.resizedFrame(
            from: currentFrame,
            to: NSSize(width: 800, height: 400),
            focusing: focus
        )

        XCTAssertEqual(
            resizedFrame.minX + resizedFrame.width * focus.x,
            currentFrame.minX + currentFrame.width * focus.x,
            accuracy: 0.001
        )
        XCTAssertEqual(
            resizedFrame.minY + resizedFrame.height * focus.y,
            currentFrame.minY + currentFrame.height * focus.y,
            accuracy: 0.001
        )
    }

    func testPinCloseButtonIsInsetInsideTheImageTopLeftCorner() {
        let imageBounds = NSRect(x: 0, y: 0, width: 800, height: 500)

        let buttonFrame = PinImageLayout.closeButtonFrame(in: imageBounds)

        XCTAssertEqual(buttonFrame.minX, 8, accuracy: 0.001)
        XCTAssertEqual(buttonFrame.maxY, imageBounds.maxY - 8, accuracy: 0.001)
        XCTAssertTrue(imageBounds.contains(buttonFrame))
    }

    func testPinCloseButtonUsesOpaqueContentBoundsInsteadOfShadowPadding() throws {
        let image = try Self.makeImage(
            width: 100,
            height: 80,
            opaqueRect: CGRect(x: 10, y: 8, width: 80, height: 60),
            backgroundAlpha: 96
        )
        let normalizedContentRect = PinImageLayout.normalizedContentRect(for: image)
        let contentRect = PinImageLayout.contentRect(
            in: NSRect(x: 0, y: 0, width: 1_000, height: 800),
            normalizedContentRect: normalizedContentRect
        )

        let buttonFrame = PinImageLayout.closeButtonFrame(in: contentRect)
        let contentView = PinContentView(
            frame: NSRect(x: 0, y: 0, width: 1_000, height: 800)
        )
        contentView.image = NSImage(
            cgImage: image,
            size: NSSize(width: 1_000, height: 800)
        )
        let button = try XCTUnwrap(contentView.subviews.compactMap { $0 as? NSButton }.first)

        XCTAssertEqual(contentRect, NSRect(x: 100, y: 120, width: 800, height: 600))
        XCTAssertEqual(buttonFrame.minX, 108, accuracy: 0.001)
        XCTAssertEqual(buttonFrame.maxY, 712, accuracy: 0.001)
        XCTAssertTrue(contentRect.contains(buttonFrame))
        XCTAssertEqual(button.frame, buttonFrame)
    }

    func testOpaquePinImageKeepsTheWholeImageAsContentBounds() throws {
        let image = try Self.makeImage(
            width: 100,
            height: 80,
            opaqueRect: CGRect(x: 0, y: 0, width: 100, height: 80),
            backgroundAlpha: 255
        )

        let normalizedContentRect = PinImageLayout.normalizedContentRect(for: image)

        XCTAssertEqual(normalizedContentRect, PinImageLayout.fullNormalizedContentRect)
    }

    func testImagePinOnlyShowsCloseAndKeepsActionsInContextMenu() throws {
        _ = NSApplication.shared
        let frame = NSRect(x: 100, y: 120, width: 380, height: 180)
        let pin = PinWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        let content = PinContentView(frame: pin.contentView!.bounds)
        content.pinWindow = pin
        content.image = try Self.makeImage(edgeAlpha: 255)
        pin.contentView = content
        pin.orderFrontRegardless()
        defer { pin.dismiss() }

        let buttons = content.subviews.compactMap { $0 as? NSButton }
        XCTAssertEqual(buttons.compactMap { $0.accessibilityLabel() }, [L10n.pinToolbarClose])
        let button = try XCTUnwrap(buttons.first)
        XCTAssertEqual(button.frame.width, button.frame.height)
        let event = try XCTUnwrap(Self.mouseEvent(type: .rightMouseDown, at: NSPoint(x: 50, y: 50)))
        let menu = try XCTUnwrap(content.menu(for: event))
        XCTAssertEqual(menu.items.filter { !$0.isSeparatorItem }.map(\.title),
                       [L10n.pinToolbarCopy, L10n.pinToolbarEdit, L10n.tipOCR, L10n.pinResetZoom])
        XCTAssertTrue(menu.items.filter { !$0.isSeparatorItem }.allSatisfy { $0.target === content })
        button.performClick(nil)
        XCTAssertFalse(pin.isVisible)
    }

    func testAllEdgesAndCornersResizeWithoutMovingOppositeAnchor() throws {
        _ = NSApplication.shared
        let start = NSRect(x: 300, y: 300, width: 320, height: 160)
        let cases: [(point: NSPoint, delta: NSPoint, origin: NSPoint)] = [
            (NSPoint(x: 2, y: 80), NSPoint(x: -80, y: 0), NSPoint(x: 220, y: 280)),
            (NSPoint(x: 318, y: 80), NSPoint(x: 80, y: 0), NSPoint(x: 300, y: 280)),
            (NSPoint(x: 160, y: 158), NSPoint(x: 0, y: 40), NSPoint(x: 260, y: 300)),
            (NSPoint(x: 160, y: 2), NSPoint(x: 0, y: -40), NSPoint(x: 260, y: 260)),
            (NSPoint(x: 5, y: 155), NSPoint(x: -80, y: 40), NSPoint(x: 220, y: 300)),
            (NSPoint(x: 315, y: 155), NSPoint(x: 80, y: 40), NSPoint(x: 300, y: 300)),
            (NSPoint(x: 5, y: 5), NSPoint(x: -80, y: -40), NSPoint(x: 220, y: 260)),
            (NSPoint(x: 315, y: 5), NSPoint(x: 80, y: -40), NSPoint(x: 300, y: 260)),
        ]
        for (point, delta, origin) in cases {
            let pin = PinWindow(contentRect: start, styleMask: .borderless, backing: .buffered, defer: false)
            let content = PinContentView(frame: pin.contentView!.bounds)
            content.image = try Self.makeImage(edgeAlpha: 255)
            pin.contentView = content
            let end = NSPoint(x: point.x + delta.x, y: point.y + delta.y)
            content.mouseDown(with: try XCTUnwrap(Self.mouseEvent(type: .leftMouseDown, at: point)))
            content.mouseDragged(with: try XCTUnwrap(Self.mouseEvent(type: .leftMouseDragged, at: end)))
            content.mouseUp(with: try XCTUnwrap(Self.mouseEvent(type: .leftMouseUp, at: end)))
            XCTAssertEqual(pin.frame, NSRect(origin: origin, size: NSSize(width: 400, height: 200)), "Drag at \(point)")
        }
    }

    func testEdgeResizeLeavesTheCenterAndCloseButtonFree() {
        let bounds = NSRect(x: 0, y: 0, width: 120, height: 48)
        let regions = PinImageLayout.resizeRegions(in: bounds)
        XCTAssertFalse(regions.contains { $0.rect.contains(NSPoint(x: bounds.midX, y: bounds.midY)) })
        let close = PinImageLayout.closeButtonFrame(in: bounds)
        XCTAssertFalse(regions.contains { $0.rect.contains(NSPoint(x: close.midX, y: close.midY)) })
        XCTAssertTrue(bounds.contains(close))
    }

    func testSmallPinKeepsRoomForMovingAndResizingWhileCloseIsVisible() {
        for side in [24, 32, 48, 64, 80] {
            let bounds = NSRect(x: 0, y: 0, width: side, height: side)
            let button = PinImageLayout.closeButtonFrame(in: bounds)
            XCTAssertTrue(bounds.contains(button))
            XCTAssertGreaterThan(button.width, 0)
            XCTAssertFalse(button.contains(NSPoint(x: bounds.midX, y: bounds.midY)))
            for region in PinImageLayout.resizeRegions(in: bounds) {
                XCTAssertFalse(button.contains(region.rect), "No space for \(region.position) at \(side) pt")
            }
        }
    }

    func testEdgeResizeThenPinchAndScrollUseCurrentScale() throws {
        _ = NSApplication.shared
        let frame = NSRect(x: 300, y: 300, width: 320, height: 160)
        let pin = PinWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        let content = PinContentView(frame: pin.contentView!.bounds)
        content.image = try Self.makeImage(edgeAlpha: 255)
        pin.contentView = content
        let right = NSPoint(x: 318, y: 80)
        let end = NSPoint(x: 158, y: 80)
        content.mouseDown(with: try XCTUnwrap(Self.mouseEvent(type: .leftMouseDown, at: right)))
        content.mouseDragged(with: try XCTUnwrap(Self.mouseEvent(type: .leftMouseDragged, at: end)))
        content.mouseUp(with: try XCTUnwrap(Self.mouseEvent(type: .leftMouseUp, at: end)))
        XCTAssertEqual(pin.frame, NSRect(x: 300, y: 340, width: 160, height: 80))

        final class Pinch: NSEvent {
            override var type: NSEvent.EventType { .magnify }
            override var magnification: CGFloat { 0.25 }
            override var phase: NSEvent.Phase { .ended }
            override var locationInWindow: NSPoint { NSPoint(x: 80, y: 40) }
        }
        content.magnify(with: Pinch())
        XCTAssertEqual(pin.frame, NSRect(x: 280, y: 330, width: 200, height: 100))
        let wheel = try XCTUnwrap(CGEvent(
            scrollWheelEvent2Source: nil, units: .pixel,
            wheelCount: 1, wheel1: -40, wheel2: 0, wheel3: 0
        ))
        content.scrollWheel(with: try XCTUnwrap(NSEvent(cgEvent: wheel)))
        XCTAssertLessThan(pin.frame.width, 200)
        XCTAssertEqual(pin.frame.width, pin.frame.height * 2, accuracy: 1)
    }

    func testPinCopyWritesPNGAndTIFFToPasteboard() throws {
        let image = try Self.makeImage(edgeAlpha: 255)
        let pasteboard = NSPasteboard(
            name: NSPasteboard.Name("capcap.pin-copy-tests.\(UUID().uuidString)")
        )

        ClipboardManager.copyToClipboard(image: image, pasteboard: pasteboard)

        XCTAssertNotNil(pasteboard.data(forType: .png))
        XCTAssertNotNil(pasteboard.data(forType: .tiff))
    }

    func testPinDragPayloadProvidesImageDataAndTemporaryPNGFile() throws {
        let image = try Self.makeImage(edgeAlpha: 255)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "capcap-pin-drag-tests-\(UUID().uuidString)",
            isDirectory: true
        )
        defer { try? FileManager.default.removeItem(at: directory) }

        let payload = try XCTUnwrap(PinImageDragPayload.make(from: image, in: directory))
        let fileURLString = try XCTUnwrap(
            payload.pasteboardItem.string(forType: .fileURL)
        )
        let pasteboardFileURL = try XCTUnwrap(URL(string: fileURLString))
        let pngData = try XCTUnwrap(payload.pasteboardItem.data(forType: .png))
        let pasteboard = NSPasteboard(
            name: NSPasteboard.Name("capcap.pin-drag-tests.\(UUID().uuidString)")
        )
        pasteboard.clearContents()
        XCTAssertTrue(pasteboard.writeObjects([payload.pasteboardItem]))
        let readableFileURLs = pasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [URL]

        XCTAssertEqual(pasteboardFileURL.standardizedFileURL, payload.temporaryFileURL.standardizedFileURL)
        XCTAssertEqual(try Data(contentsOf: payload.temporaryFileURL), pngData)
        XCTAssertNotNil(payload.pasteboardItem.data(forType: .tiff))
        XCTAssertEqual(readableFileURLs?.first?.standardizedFileURL, payload.temporaryFileURL.standardizedFileURL)
        XCTAssertNotNil(NSImage(pasteboard: pasteboard))
    }

    private static func mouseEvent(type: NSEvent.EventType, at point: NSPoint) -> NSEvent? {
        NSEvent.mouseEvent(
            with: type,
            location: point,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        )
    }

    private static func makeImage(edgeAlpha: UInt8) throws -> NSImage {
        let width = 3
        let height = 3
        var pixels = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width where x == 0 || x == width - 1 || y == 0 || y == height - 1 {
                let offset = (y * width + x) * 4
                pixels[offset] = edgeAlpha
                pixels[offset + 1] = edgeAlpha
                pixels[offset + 2] = edgeAlpha
                pixels[offset + 3] = edgeAlpha
            }
        }

        let cgImage = pixels.withUnsafeMutableBytes { bytes in
            let context = CGContext(
                data: bytes.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
            return context?.makeImage()
        }
        return NSImage(
            cgImage: try XCTUnwrap(cgImage),
            size: NSSize(width: width, height: height)
        )
    }

    private static func makeImage(
        width: Int,
        height: Int,
        opaqueRect: CGRect,
        backgroundAlpha: UInt8
    ) throws -> CGImage {
        var pixels = [UInt8](repeating: backgroundAlpha, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let offset = (y * width + x) * 4
                pixels[offset] = backgroundAlpha
                pixels[offset + 1] = backgroundAlpha
                pixels[offset + 2] = backgroundAlpha
                pixels[offset + 3] = backgroundAlpha

                if opaqueRect.contains(CGPoint(x: x, y: y)) {
                    pixels[offset] = 255
                    pixels[offset + 1] = 255
                    pixels[offset + 2] = 255
                    pixels[offset + 3] = 255
                }
            }
        }

        let provider = try XCTUnwrap(CGDataProvider(data: Data(pixels) as CFData))
        return try XCTUnwrap(
            CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent
            )
        )
    }
}
