import CoreGraphics
import XCTest
@testable import WidgetDomain
@testable import WidgetPresentation

final class CanvasMetricsTests: XCTestCase {
    func testDeleteControlStaysInsideShorterTileDimension() {
        for (size, expected) in [
            (CGSize(width: 100, height: 60), CGFloat(44)),
            (CGSize(width: 28, height: 100), CGFloat(28)),
            (CGSize(width: 100, height: 14.5), CGFloat(14.5))
        ] {
            XCTAssertEqual(CanvasMetrics.deleteControlSide(in: size), expected)
        }
    }

    func testPaletteAndSquareShareGeometryAcrossAvailableSizes() {
        let sizes = [
            CGSize(width: 320, height: 548),
            CGSize(width: 393, height: 759),
            CGSize(width: 700, height: 280),
            CGSize(width: 1024, height: 1320)
        ]

        for size in sizes {
            let metrics = CanvasMetrics(size: size, entryCount: 5)
            XCTAssertGreaterThan(metrics.canvas.width, 0)
            XCTAssertEqual(metrics.canvas.width, metrics.canvas.height, accuracy: 1e-9)
            XCTAssertGreaterThanOrEqual(metrics.canvas.minX, 0)
            XCTAssertLessThanOrEqual(metrics.canvas.maxX, size.width)
            XCTAssertGreaterThanOrEqual(metrics.canvas.minY, 0)
            XCTAssertLessThan(metrics.canvas.maxY, metrics.palette.minY)
            XCTAssertGreaterThanOrEqual(metrics.palette.minX, 0)
            XCTAssertLessThanOrEqual(metrics.palette.maxX, size.width)
            XCTAssertLessThanOrEqual(metrics.palette.maxY, size.height)

            let first = metrics.normalized(metrics.canvas.origin)
            let last = metrics.normalized(CGPoint(x: metrics.canvas.maxX, y: metrics.canvas.maxY))
            XCTAssertEqual(first.x, 0, accuracy: 1e-9)
            XCTAssertEqual(first.y, 0, accuracy: 1e-9)
            XCTAssertEqual(last.x, 1, accuracy: 1e-9)
            XCTAssertEqual(last.y, 1, accuracy: 1e-9)

            XCTAssertEqual(metrics.slots.map(\.index), Array(0..<5))
            for slot in metrics.slots {
                XCTAssertEqual(metrics.slot(at: CGPoint(x: slot.rect.midX, y: slot.rect.midY)), slot)
            }
            XCTAssertNil(metrics.slot(at: CGPoint(x: metrics.palette.midX, y: metrics.palette.minY)))
            XCTAssertNil(metrics.slot(at: CGPoint(x: CGFloat.nan, y: metrics.palette.midY)))
        }
    }

    func testFractionalCanvasEdgesStayInclusiveWithoutAcceptingOutsidePoints() {
        let sizes = [
            CGSize(width: 393, height: 759 + 1.0 / 3),
            CGSize(width: 852, height: 361 + 1.0 / 3)
        ]
        let original = Widget(id: UUID(), color: .skyBlue)
        let added = Widget(id: UUID(), color: .hotPink)

        for size in sizes {
            let metrics = CanvasMetrics(size: size, entryCount: 5)
            let canvas = metrics.canvas
            let initial = WidgetLayout().dropping(original, at: metrics.normalized(
                CGPoint(x: canvas.midX, y: canvas.midY)
            ))

            let right = metrics.normalized(CGPoint(x: canvas.maxX, y: canvas.midY))
            XCTAssertEqual(right.x, 1)
            XCTAssertEqual(initial.dropping(added, at: right).root,
                           .group(.horizontal, [.leaf(original), .leaf(added)]))

            let bottom = metrics.normalized(CGPoint(x: canvas.midX, y: canvas.maxY))
            XCTAssertEqual(bottom.y, 1)
            XCTAssertEqual(initial.dropping(added, at: bottom).root,
                           .group(.vertical, [.leaf(original), .leaf(added)]))

            let corner = metrics.normalized(CGPoint(x: canvas.maxX, y: canvas.maxY))
            XCTAssertEqual(corner, CGPoint(x: 1, y: 1))

            let invalid = [
                CGPoint(x: canvas.maxX.nextUp, y: canvas.midY),
                CGPoint(x: canvas.midX, y: canvas.maxY.nextUp),
                CGPoint(x: canvas.minX.nextDown, y: canvas.midY),
                CGPoint(x: canvas.midX, y: canvas.minY.nextDown),
                CGPoint(x: CGFloat.nan, y: canvas.midY),
                CGPoint(x: canvas.midX, y: CGFloat.infinity)
            ]
            for point in invalid {
                let normalized = metrics.normalized(point)
                XCTAssertTrue(normalized.x.isNaN && normalized.y.isNaN)
                XCTAssertEqual(initial.dropping(added, at: normalized), initial)
            }
        }
    }

    func testOutsideAndUnavailableCanvasProduceRejectedDrop() {
        let layout = WidgetLayout()
        let widget = Widget(id: UUID(), color: .skyBlue)
        let metrics = CanvasMetrics(size: CGSize(width: 393, height: 759), entryCount: 5)
        let outside = metrics.normalized(CGPoint(x: metrics.canvas.midX, y: metrics.canvas.maxY + 1))
        XCTAssertTrue(outside.x.isNaN && outside.y.isNaN)
        XCTAssertEqual(layout.dropping(widget, at: outside), layout)

        let unavailable = CanvasMetrics(size: .zero, entryCount: 5).normalized(.zero)
        XCTAssertTrue(unavailable.x.isNaN && unavailable.y.isNaN)
        XCTAssertEqual(layout.dropping(widget, at: unavailable), layout)
    }

    func testZeroAndSingleEntryAndUnavailableGeometry() {
        let size = CGSize(width: 393, height: 759)
        let empty = CanvasMetrics(size: size, entryCount: 0)
        let single = CanvasMetrics(size: size, entryCount: 1)
        XCTAssertTrue(empty.slots.isEmpty)
        XCTAssertEqual(empty.palette, .zero)
        XCTAssertEqual(empty.pageCount, 0)
        XCTAssertEqual(single.slots.count, 1)
        XCTAssertEqual(single.slots[0].rect.size, CGSize(width: 50, height: 50))
        XCTAssertEqual(single.slots[0].rect.midX, size.width / 2, accuracy: 1e-9)
        XCTAssertEqual(single.pageCount, 1)
        XCTAssertNil(single.previousButton)
        XCTAssertNil(single.nextButton)
        XCTAssertGreaterThan(empty.canvas.midY, single.canvas.midY)

        for invalid in [CGSize.zero, CGSize(width: -1, height: 800),
                        CGSize(width: CGFloat.nan, height: 600), CGSize(width: 300, height: CGFloat.infinity),
                        CGSize(width: 100, height: 800), CGSize(width: 400, height: 90)] {
            let metrics = CanvasMetrics(size: invalid, entryCount: 20)
            XCTAssertTrue(metrics.slots.isEmpty)
            XCTAssertEqual(metrics.palette, .zero)
            XCTAssertEqual(metrics.pageCount, 0)
            XCTAssertTrue(metrics.canvas.width.isFinite && metrics.canvas.height.isFinite)
        }
    }

    func testUnrepresentableViewportSuppressesCanvasAndPalette() {
        for size in [CGSize(width: CGFloat.greatestFiniteMagnitude, height: 800),
                     CGSize(width: 400, height: CGFloat.greatestFiniteMagnitude)] {
            let metrics = CanvasMetrics(size: size, entryCount: 5)
            XCTAssertEqual(metrics.canvas, .zero)
            XCTAssertEqual(metrics.palette, .zero)
            XCTAssertTrue(metrics.slots.isEmpty)
            let normalized = metrics.normalized(metrics.canvas.origin)
            XCTAssertTrue(normalized.x.isNaN && normalized.y.isNaN)
        }
    }

    func testPagingKeepsAllEntriesReachableAndControlsInBounds() {
        for size in [CGSize(width: 320, height: 600), CGSize(width: 393, height: 759),
                     CGSize(width: 700, height: 300), CGSize(width: 1024, height: 1300),
                     CGSize(width: 139, height: 400), CGSize(width: 393, height: 759 + 1.0 / 3)] {
            let count = 29
            let first = CanvasMetrics(size: size, entryCount: count, requestedPage: -10)
            XCTAssertEqual(first.page, 0)
            XCTAssertGreaterThan(first.pageCount, 1)
            var indices: [Int] = []
            for page in 0..<first.pageCount {
                let metrics = CanvasMetrics(size: size, entryCount: count, requestedPage: page)
                XCTAssertEqual(metrics.page, page)
                XCTAssertEqual(metrics.pageCount, first.pageCount)
                XCTAssertFalse(metrics.slots.isEmpty)
                XCTAssertLessThanOrEqual(metrics.palette.maxX, size.width + 1e-9)
                XCTAssertGreaterThanOrEqual(metrics.palette.minX, -1e-9)
                XCTAssertLessThan(metrics.canvas.maxY, metrics.palette.minY)
                guard let previous = metrics.previousButton, let next = metrics.nextButton else {
                    XCTFail("Missing paging controls")
                    continue
                }
                XCTAssertEqual(previous.size, CGSize(width: 44, height: 44))
                XCTAssertEqual(next.size, CGSize(width: 44, height: 44))
                XCTAssertNil(metrics.slot(at: CGPoint(x: previous.midX, y: previous.midY)))
                XCTAssertNil(metrics.slot(at: CGPoint(x: next.midX, y: next.midY)))
                var edge = previous.maxX
                for slot in metrics.slots {
                    XCTAssertEqual(slot.rect.size, CGSize(width: 50, height: 50))
                    XCTAssertGreaterThanOrEqual(slot.rect.minX + 1e-9, edge)
                    XCTAssertEqual(metrics.slot(at: CGPoint(x: slot.rect.midX, y: slot.rect.midY)), slot)
                    indices.append(slot.index)
                    edge = slot.rect.maxX
                }
                XCTAssertGreaterThanOrEqual(next.minX + 1e-9, edge)
            }
            XCTAssertEqual(indices, Array(0..<count))

            let last = CanvasMetrics(size: size, entryCount: count, requestedPage: .max)
            XCTAssertEqual(last.page, first.pageCount - 1)
            XCTAssertEqual(last.slots.last?.index, count - 1)
        }

        let wide = CanvasMetrics(size: CGSize(width: 1024, height: 1300), entryCount: 12, requestedPage: 100)
        XCTAssertEqual(wide.page, 0)
        XCTAssertEqual(wide.slots.map(\.index), Array(0..<12))
        XCTAssertNil(wide.previousButton)
    }
}
