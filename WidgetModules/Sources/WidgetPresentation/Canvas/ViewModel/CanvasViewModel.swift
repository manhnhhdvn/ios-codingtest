import CoreGraphics
import Foundation
import Observation
import WidgetDomain
import WidgetConfiguration

struct CanvasDragSession: Equatable {
    let token: UUID
    let widget: Widget
    var location: CGPoint
}

struct WidgetRenderItem: Identifiable, Equatable {
    enum Phase: Equatable {
        case committed
        case floating
        case preview
    }

    enum MotionTarget: Equatable {
        case floating
        case placed(CGRect)
    }

    let widget: Widget
    let rect: CGRect
    let phase: Phase

    var id: UUID { widget.id }
    var cornerRadius: CGFloat { phase == .floating ? 25 : 36 }
    var isActive: Bool { phase != .committed }

    var motionTarget: MotionTarget {
        phase == .floating ? .floating : .placed(rect)
    }
}

struct CanvasPresentation {
    let items: [WidgetRenderItem]
    let activePaletteID: String?
    let showGreeting: Bool
}

@MainActor
@Observable
final class CanvasViewModel {
    private struct State {
        var history = LayoutHistory()
        var session: CanvasDragSession?
    }

    let configuration: PaletteConfiguration

    private let makeID: () -> UUID
    private var state = State()

    var layout: WidgetLayout { state.history.current }
    var canUndo: Bool { state.history.canUndo }
    var canRedo: Bool { state.history.canRedo }
    var session: CanvasDragSession? { state.session }

    init(configuration: PaletteConfiguration, makeID: @escaping () -> UUID = UUID.init) {
        self.configuration = configuration
        self.makeID = makeID
    }

    @discardableResult
    func begin(token: UUID, at source: CGPoint, location: CGPoint, in metrics: CanvasMetrics) -> Bool {
        guard session == nil, let slot = metrics.slot(at: source),
              configuration.entries.indices.contains(slot.index),
              location.x.isFinite, location.y.isFinite else { return false }

        let widget = Widget(id: makeID(), color: configuration.entries[slot.index].color)
        let unit = CGRect(x: 0, y: 0, width: 1, height: 1)
        guard !layout.frames(in: unit).contains(where: { $0.id == widget.id }) else { return false }
        state.session = CanvasDragSession(token: token, widget: widget, location: location)
        return true
    }

    func move(token: UUID, to location: CGPoint) {
        guard session?.token == token, location.x.isFinite, location.y.isFinite else { return }
        state.session?.location = location
    }

    @discardableResult
    func end(token: UUID, at location: CGPoint, in metrics: CanvasMetrics) -> Bool {
        guard let session, session.token == token else { return false }

        let proposed = proposedDrop(session.widget, at: metrics.normalized(location), in: metrics)
        var history = state.history
        let accepted = history.commit(proposed.layout)
        state = State(history: history, session: nil)
        return accepted
    }

    func cancel(token: UUID) {
        guard session?.token == token else { return }
        state.session = nil
    }

    func activate(entryAt index: Int, in metrics: CanvasMetrics) {
        guard session == nil, configuration.entries.indices.contains(index),
              metrics.slots.contains(where: { $0.index == index }),
              metrics.canvas.width > 0 else { return }

        let widget = Widget(id: makeID(), color: configuration.entries[index].color)
        let proposed = proposedDrop(widget, at: CGPoint(x: 0.5, y: 0.5), in: metrics)
        state.history.commit(proposed.layout)
    }

    @discardableResult
    func undo() -> Bool {
        var history = state.history
        let changed = history.undo()
        state = State(history: history, session: nil)
        return changed
    }

    @discardableResult
    func redo() -> Bool {
        var history = state.history
        let changed = history.redo()
        state = State(history: history, session: nil)
        return changed
    }

    @discardableResult
    func reset() -> Bool {
        var history = state.history
        let changed = history.reset()
        state = State(history: history, session: nil)
        return changed
    }

    func presentation(in metrics: CanvasMetrics) -> CanvasPresentation {
        let proposed = session.map {
            proposedDrop($0.widget, at: metrics.normalized($0.location), in: metrics)
        } ?? (layout: layout, frames: layout.frames(in: metrics.canvas))
        let acceptedPreview = proposed.layout != layout

        var items = proposed.frames.map { frame in
            WidgetRenderItem(widget: frame.widget, rect: frame.rect,
                             phase: frame.id == session?.widget.id ? .preview : .committed)
        }

        if let session, !acceptedPreview {
            let diameter = CanvasMetrics.controlDiameter
            let floating = CGRect(x: session.location.x - diameter / 2,
                                  y: session.location.y - diameter / 2,
                                  width: diameter, height: diameter)
            items.append(WidgetRenderItem(widget: session.widget, rect: floating, phase: .floating))
        }

        return CanvasPresentation(items: items, activePaletteID: session?.widget.color.id,
                                  showGreeting: layout.isEmpty)
    }

    private func proposedDrop(_ widget: Widget, at point: CGPoint, in metrics: CanvasMetrics)
        -> (layout: WidgetLayout, frames: [WidgetFrame]) {
        let proposed = layout.dropping(widget, at: point)
        let frames = proposed.frames(in: metrics.canvas)
        // Valid normalized partitions may still be unrepresentable in the actual canvas.
        if proposed != layout && frames.isEmpty {
            return (layout, layout.frames(in: metrics.canvas))
        }
        return (proposed, frames)
    }
}
