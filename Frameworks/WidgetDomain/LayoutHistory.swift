public struct LayoutHistory {
    public static let limit = 50

    public private(set) var current = WidgetLayout()
    private var previous: [WidgetLayout] = []
    private var next: [WidgetLayout] = []

    public init() {}

    public var canUndo: Bool { !previous.isEmpty }
    public var canRedo: Bool { !next.isEmpty }

    @discardableResult
    public mutating func commit(_ layout: WidgetLayout) -> Bool {
        guard layout != current else { return false }

        previous.append(current)
        if previous.count > Self.limit {
            previous.removeFirst(previous.count - Self.limit)
        }
        current = layout
        next.removeAll()
        return true
    }

    @discardableResult
    public mutating func undo() -> Bool {
        guard let restored = previous.popLast() else { return false }

        next.append(current)
        current = restored
        return true
    }

    @discardableResult
    public mutating func redo() -> Bool {
        guard let restored = next.popLast() else { return false }

        previous.append(current)
        current = restored
        return true
    }

    @discardableResult
    public mutating func reset() -> Bool {
        commit(WidgetLayout())
    }
}
