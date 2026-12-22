import CoreGraphics
import Foundation

public struct WidgetFrame: Identifiable, Equatable {
    public let widget: Widget
    public let rect: CGRect

    public var id: UUID { widget.id }
}

enum SplitAxis: Equatable {
    case horizontal
    case vertical
}

indirect enum LayoutNode: Equatable {
    case leaf(Widget)
    case group(SplitAxis, [LayoutNode])
}

public struct WidgetLayout: Equatable {
    let root: LayoutNode?

    public var isEmpty: Bool { root == nil }

    private static let unitRect = CGRect(x: 0, y: 0, width: 1, height: 1)
    private static let minimumDimension: CGFloat = 1.0 / 12.0
    private static let minimumTolerance: CGFloat = 1e-9

    public init() {
        root = nil
    }

    private init(root: LayoutNode) {
        self.root = root
    }

    public func frames(in canvas: CGRect) -> [WidgetFrame] {
        guard let root else { return [] }

        var frames: [WidgetFrame] = []
        guard root.appendFrames(in: canvas, to: &frames) else { return [] }
        return frames
    }

    public func removing(id: UUID) -> WidgetLayout {
        guard let remaining = root?.removing(id: id) else { return WidgetLayout() }
        return WidgetLayout(root: remaining)
    }

    public func dropping(_ widget: Widget, at point: CGPoint) -> WidgetLayout {
        guard point.x.isFinite, point.y.isFinite,
              (0...1).contains(point.x), (0...1).contains(point.y) else {
            return self
        }

        guard let root else {
            return WidgetLayout(root: .leaf(widget))
        }

        let currentFrames = frames(in: Self.unitRect)
        guard !currentFrames.contains(where: { $0.id == widget.id }),
              let target = currentFrames.first(where: { $0.contains(point) }) else {
            return self
        }

        let edge = DropEdge.nearest(to: point, in: target.rect)
        guard let updatedRoot = root.inserting(widget, beside: target.id, on: edge) else {
            return self
        }

        let candidate = WidgetLayout(root: updatedRoot)
        let updatedFrames = candidate.frames(in: Self.unitRect)
        guard updatedFrames.count == currentFrames.count + 1,
              updatedFrames.allSatisfy({
                  $0.rect.width + Self.minimumTolerance >= Self.minimumDimension
                      && $0.rect.height + Self.minimumTolerance >= Self.minimumDimension
              }) else {
            return self
        }

        return candidate
    }
}

private extension LayoutNode {
    func appendFrames(in rect: CGRect, to frames: inout [WidgetFrame]) -> Bool {
        guard WidgetGeometry.isRepresentable(rect) else { return false }

        switch self {
        case let .leaf(widget):
            frames.append(WidgetFrame(widget: widget, rect: rect))
        case let .group(axis, children):
            let horizontal = axis == .horizontal
            let origin = horizontal ? rect.minX : rect.minY
            let span = horizontal ? rect.width : rect.height
            let maximum = horizontal ? rect.maxX : rect.maxY
            let expectedSpan = span / CGFloat(children.count)
            var start = origin

            for (index, child) in children.enumerated() {
                // Reuse each boundary for its neighbor and preserve the final parent edge.
                let fraction = CGFloat(index + 1) / CGFloat(children.count)
                let end = index == children.count - 1 ? maximum : origin + span * fraction
                let childSpan = end - start
                guard childSpan.represents(expectedSpan) else { return false }
                let childRect = horizontal
                    ? CGRect(x: start, y: rect.minY, width: childSpan, height: rect.height)
                    : CGRect(x: rect.minX, y: start, width: rect.width, height: childSpan)

                guard child.appendFrames(in: childRect, to: &frames) else { return false }
                start = end
            }
        }

        return true
    }

    func removing(id: UUID) -> LayoutNode? {
        switch self {
        case let .leaf(widget):
            return widget.id == id ? nil : self
        case let .group(axis, children):
            let survivors = children.compactMap { $0.removing(id: id) }
            if survivors.count < 2 {
                return survivors.first
            }
            // Preserve each remaining equal partition, including newly adjacent same-axis groups.
            return .group(axis, survivors)
        }
    }

    func inserting(_ widget: Widget, beside target: UUID, on edge: DropEdge) -> LayoutNode? {
        switch self {
        case let .leaf(existing):
            guard existing.id == target else { return nil }
            let newLeaf = LayoutNode.leaf(widget)
            let children = edge.isBefore ? [newLeaf, self] : [self, newLeaf]
            return .group(edge.axis, children)

        case let .group(axis, children):
            var updated = children
            for (index, child) in children.enumerated() {
                if axis == edge.axis, case let .leaf(existing) = child, existing.id == target {
                    updated.insert(.leaf(widget), at: edge.isBefore ? index : index + 1)
                    return .group(axis, updated)
                }

                if let replacement = child.inserting(widget, beside: target, on: edge) {
                    updated[index] = replacement
                    return .group(axis, updated)
                }
            }
            return nil
        }
    }
}

public enum WidgetGeometry {
    public static func isRepresentable(_ rect: CGRect) -> Bool {
        !rect.isNull && !rect.isInfinite
            && rect.origin.x.isFinite && rect.origin.y.isFinite
            && rect.size.width.isFinite && rect.size.height.isFinite
            && rect.size.width > 0 && rect.size.height > 0
            && rect.maxX.isFinite && rect.maxY.isFinite
            && (rect.maxX - rect.origin.x).represents(rect.size.width)
            && (rect.maxY - rect.origin.y).represents(rect.size.height)
    }
}

private extension CGFloat {
    // A distant origin can round away a small span or make equal subdivisions unequal.
    func represents(_ expected: CGFloat) -> Bool {
        self > 0 && isFinite && expected > 0 && abs(self / expected - 1) <= 1e-9
    }
}

private extension WidgetFrame {
    func contains(_ point: CGPoint) -> Bool {
        // Intervals are half-open except at the outer right and bottom canvas edges.
        point.x >= rect.minX && (point.x < rect.maxX || (rect.maxX == 1 && point.x == 1))
            && point.y >= rect.minY && (point.y < rect.maxY || (rect.maxY == 1 && point.y == 1))
    }
}

private enum DropEdge {
    case bottom
    case trailing
    case top
    case leading

    var axis: SplitAxis {
        switch self {
        case .leading, .trailing: .horizontal
        case .top, .bottom: .vertical
        }
    }

    var isBefore: Bool {
        self == .leading || self == .top
    }

    static func nearest(to point: CGPoint, in rect: CGRect) -> DropEdge {
        let x = (point.x - rect.minX) / rect.width
        let y = (point.y - rect.minY) / rect.height
        let limit = min(1 - y, 1 - x, y, x) + 1e-12
        // Compare in priority order so corners and centers pick a stable edge.
        if 1 - y <= limit { return .bottom }
        if 1 - x <= limit { return .trailing }
        if y <= limit { return .top }
        return .leading
    }
}
