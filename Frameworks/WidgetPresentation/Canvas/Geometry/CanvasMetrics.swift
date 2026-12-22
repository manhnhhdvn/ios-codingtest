import CoreGraphics
import WidgetDomain

struct PaletteSlot: Identifiable, Equatable {
    let index: Int
    let rect: CGRect

    var id: Int { index }
}

struct CanvasMetrics: Equatable {
    static let controlDiameter: CGFloat = 50

    static func deleteControlSide(in size: CGSize) -> CGFloat {
        min(44, size.width, size.height)
    }
    private static let paletteHeight: CGFloat = 66
    private static let pageButtonSize: CGFloat = 44

    let canvas: CGRect
    let palette: CGRect
    let slots: [PaletteSlot]
    let previousButton: CGRect?
    let nextButton: CGRect?
    let page: Int
    let pageCount: Int

    init(size: CGSize, entryCount: Int, requestedPage: Int = 0) {
        let width = size.width.isFinite ? max(0, size.width) : 0
        let height = size.height.isFinite ? max(0, size.height) : 0
        let count = max(0, entryCount)
        let control = Self.controlDiameter
        let button = Self.pageButtonSize
        let normalWidth = max(0, width - 16)

        let directWidth = CGFloat(count) * control
        let needsPaging = directWidth > width
        let minimumPagedWidth = 2 * button + control
        let usableWidth = needsPaging ? max(normalWidth, minimumPagedWidth) : max(normalWidth, directWidth)
        let canShow = width > 0 && height >= Self.paletteHeight + 8 + 33 && count > 0
            && (needsPaging ? width >= minimumPagedWidth : width >= directWidth)

        var paletteRect = CGRect.zero
        var visibleSlots: [PaletteSlot] = []
        var previous: CGRect?
        var next: CGRect?
        var selectedPage = 0
        var numberOfPages = 0

        if canShow {
            let maximumSlots = floor((usableWidth - (needsPaging ? 2 * button : 0)) / control)
            let capacity = maximumSlots >= CGFloat(count) ? count : Int(maximumSlots)
            numberOfPages = 1 + (count - 1) / capacity
            selectedPage = min(max(0, requestedPage), numberOfPages - 1)
            let first = selectedPage * capacity
            let visibleCount = min(capacity, count - first)

            let itemCount = visibleCount + (needsPaging ? 2 : 0)
            let fixedWidth = CGFloat(visibleCount) * control + (needsPaging ? 2 * button : 0)
            let extra = max(0, usableWidth - fixedWidth)
            let padding = min(10, extra / 2)
            let spacing = itemCount > 1 ? min(18, (extra - 2 * padding) / CGFloat(itemCount - 1)) : 0
            let paletteWidth = fixedWidth + 2 * padding + CGFloat(itemCount - 1) * spacing
            let top = height - Self.paletteHeight - 8
            paletteRect = CGRect(x: (width - paletteWidth) / 2, y: top,
                                 width: paletteWidth, height: Self.paletteHeight)

            var x = paletteRect.minX + padding
            if needsPaging {
                previous = CGRect(x: x, y: paletteRect.midY - button / 2, width: button, height: button)
                x += button + spacing
            }

            for index in first..<(first + visibleCount) {
                let rect = CGRect(x: x, y: paletteRect.midY - control / 2, width: control, height: control)
                visibleSlots.append(PaletteSlot(index: index, rect: rect))
                x += control + spacing
            }

            if needsPaging {
                next = CGRect(x: x, y: paletteRect.midY - button / 2, width: button, height: button)
            }

            // Coordinates at exceptionally large origins may collapse a fixed-size control.
            let rects = visibleSlots.map(\.rect) + [previous, next].compactMap { $0 }
            if !WidgetGeometry.isRepresentable(paletteRect) || rects.contains(where: { !WidgetGeometry.isRepresentable($0) }) {
                paletteRect = .zero
                visibleSlots = []
                previous = nil
                next = nil
                selectedPage = 0
                numberOfPages = 0
            }
        }

        palette = paletteRect
        slots = visibleSlots
        previousButton = previous
        nextButton = next
        page = selectedPage
        pageCount = numberOfPages

        let availableHeight = slots.isEmpty ? height : palette.minY
        let side = max(0, min(width - 32, availableHeight - 32))
        let candidate = CGRect(x: (width - side) / 2, y: (availableHeight - side) / 2,
                               width: side, height: side)
        canvas = WidgetGeometry.isRepresentable(candidate) ? candidate : .zero
    }

    func normalized(_ point: CGPoint) -> CGPoint {
        guard WidgetGeometry.isRepresentable(canvas), point.x.isFinite, point.y.isFinite,
              point.x >= canvas.minX, point.x <= canvas.maxX,
              point.y >= canvas.minY, point.y <= canvas.maxY else {
            return CGPoint(x: CGFloat.nan, y: CGFloat.nan)
        }

        // Classify against the actual bounds before clamping division roundoff.
        let x = point.x == canvas.maxX ? 1 : min(1, max(0, (point.x - canvas.minX) / canvas.width))
        let y = point.y == canvas.maxY ? 1 : min(1, max(0, (point.y - canvas.minY) / canvas.height))
        return CGPoint(x: x, y: y)
    }

    func slot(at point: CGPoint) -> PaletteSlot? {
        guard point.x.isFinite, point.y.isFinite else { return nil }
        return slots.first { $0.rect.contains(point) }
    }
}
