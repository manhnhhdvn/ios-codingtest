import CoreGraphics
import Foundation
import XCTest
import WidgetDomain
import WidgetConfiguration
@testable import WidgetPresentation

final class CanvasViewModelTests: XCTestCase {
    private let metrics = CanvasMetrics(size: CGSize(width: 393, height: 759), entryCount: 5)

    @MainActor
    func testFloatingPreviewAndPromotionKeepOneIdentity() throws {
        let identity = UUID()
        let model = CanvasViewModel(configuration: .standard, makeID: { identity })
        let token = UUID()
        let source = center(metrics.slots[0].rect)
        XCTAssertTrue(model.begin(token: token, at: source, location: source, in: metrics))

        let floating = model.presentation(in: metrics)
        XCTAssertEqual(floating.items.count, 1)
        XCTAssertEqual(floating.items.first?.id, identity)
        XCTAssertEqual(floating.items.first?.phase, .floating)
        XCTAssertEqual(floating.items.first?.rect.size, CGSize(width: 50, height: 50))
        XCTAssertEqual(floating.activePaletteID, "skyBlue")
        XCTAssertTrue(floating.showGreeting)

        model.move(token: token, to: center(metrics.canvas))
        let preview = model.presentation(in: metrics)
        let active = try XCTUnwrap(preview.items.first)
        XCTAssertEqual(preview.items.count, 1)
        XCTAssertEqual(active.id, identity)
        XCTAssertEqual(active.rect, metrics.canvas)
        XCTAssertEqual(active.phase, .preview)
        XCTAssertEqual(active.cornerRadius, 36)
        XCTAssertTrue(preview.showGreeting)
        XCTAssertTrue(model.layout.isEmpty)

        model.move(token: token, to: source)
        XCTAssertEqual(model.presentation(in: metrics).items, floating.items)
        model.move(token: token, to: center(metrics.canvas))
        XCTAssertTrue(model.end(token: token, at: center(metrics.canvas), in: metrics))

        let committed = model.presentation(in: metrics)
        XCTAssertEqual(committed.items.count, 1)
        XCTAssertEqual(committed.items.first?.id, identity)
        XCTAssertEqual(committed.items.first?.phase, .committed)
        XCTAssertEqual(committed.items.first?.motionTarget, active.motionTarget)
        XCTAssertNil(committed.activePaletteID)
        XCTAssertFalse(committed.showGreeting)
        XCTAssertNil(model.session)
    }

    @MainActor
    func testRapidEndRecomputesFinalEdgeAndStaleEventsCannotAffectNextSession() throws {
        let model = CanvasViewModel(configuration: .standard)
        model.activate(entryAt: 0, in: metrics)
        let original = try XCTUnwrap(model.presentation(in: metrics).items.first)
        let firstToken = UUID()
        let source = center(metrics.slots[1].rect)
        XCTAssertTrue(model.begin(token: firstToken, at: source, location: source, in: metrics))
        let candidate = try XCTUnwrap(model.session?.widget)
        XCTAssertFalse(model.begin(token: UUID(), at: source, location: source, in: metrics))
        model.move(token: firstToken, to: CGPoint(x: metrics.canvas.midX, y: metrics.canvas.maxY))
        let bottomPreview = try XCTUnwrap(model.presentation(in: metrics).items.first { $0.id == candidate.id })

        XCTAssertTrue(model.end(token: firstToken,
                                at: CGPoint(x: metrics.canvas.maxX, y: metrics.canvas.midY), in: metrics))
        let committed = model.presentation(in: metrics)
        let final = try XCTUnwrap(committed.items.first { $0.id == candidate.id })
        XCTAssertEqual(committed.items.count, 2)
        XCTAssertEqual(committed.items.first?.id, original.id)
        XCTAssertEqual(final.phase, .committed)
        XCTAssertNotEqual(final.motionTarget, bottomPreview.motionTarget)
        XCTAssertEqual(final.rect.width, metrics.canvas.width / 2, accuracy: 1e-9)
        XCTAssertFalse(model.end(token: firstToken, at: center(metrics.canvas), in: metrics))

        let secondToken = UUID()
        XCTAssertTrue(model.begin(token: secondToken, at: source, location: source, in: metrics))
        XCTAssertNotEqual(model.session?.widget.id, candidate.id)
        model.cancel(token: firstToken)
        model.move(token: firstToken, to: center(metrics.canvas))
        XCTAssertFalse(model.end(token: firstToken, at: center(metrics.canvas), in: metrics))
        XCTAssertEqual(model.session?.token, secondToken)
        XCTAssertEqual(model.session?.location, source)
        XCTAssertEqual(model.presentation(in: metrics).items.count, 3)
        model.cancel(token: secondToken)
        XCTAssertEqual(model.presentation(in: metrics).items, committed.items)
    }

    @MainActor
    func testEarlyReleaseFromFloatingAndCancellation() throws {
        let model = CanvasViewModel(configuration: .standard)
        let source = center(metrics.slots[0].rect)
        let invalid = UUID()
        XCTAssertFalse(model.begin(token: invalid, at: center(metrics.canvas), location: source, in: metrics))
        XCTAssertFalse(model.end(token: invalid, at: center(metrics.canvas), in: metrics))
        XCTAssertTrue(model.presentation(in: metrics).items.isEmpty)

        let canceled = UUID()
        XCTAssertTrue(model.begin(token: canceled, at: source, location: source, in: metrics))
        model.activate(entryAt: 2, in: metrics)
        XCTAssertTrue(model.layout.isEmpty)
        model.move(token: canceled, to: center(metrics.canvas))
        model.cancel(token: canceled)
        XCTAssertFalse(model.end(token: canceled, at: center(metrics.canvas), in: metrics))
        XCTAssertTrue(model.presentation(in: metrics).items.isEmpty)

        let token = UUID()
        XCTAssertTrue(model.begin(token: token, at: source, location: source, in: metrics))
        let floating = try XCTUnwrap(model.presentation(in: metrics).items.first)
        XCTAssertTrue(model.end(token: token, at: center(metrics.canvas), in: metrics))
        let placed = try XCTUnwrap(model.presentation(in: metrics).items.first)
        XCTAssertEqual(placed.id, floating.id)
        XCTAssertEqual(placed.phase, .committed)
        XCTAssertNotEqual(placed.motionTarget, floating.motionTarget)
    }

    @MainActor
    func testRejectedSubdivisionAndOutsideReleaseKeepCommittedLayout() {
        let model = CanvasViewModel(configuration: .standard)
        let source = center(metrics.slots[0].rect)
        let right = CGPoint(x: metrics.canvas.maxX, y: metrics.canvas.midY)
        for _ in 0..<12 {
            let token = UUID()
            XCTAssertTrue(model.begin(token: token, at: source, location: source, in: metrics))
            XCTAssertTrue(model.end(token: token, at: right, in: metrics))
        }
        let committed = model.layout
        let token = UUID()
        XCTAssertTrue(model.begin(token: token, at: source, location: right, in: metrics))
        XCTAssertEqual(model.presentation(in: metrics).items.last?.phase, .floating)
        XCTAssertFalse(model.end(token: token, at: right, in: metrics))
        XCTAssertEqual(model.layout, committed)

        let outside = UUID()
        XCTAssertTrue(model.begin(token: outside, at: source, location: source, in: metrics))
        XCTAssertFalse(model.end(token: outside, at: source, in: metrics))
        XCTAssertEqual(model.layout, committed)
        XCTAssertNil(model.session)
    }

    @MainActor
    func testCustomPalettePageSelectsCapturedValueIndependentlyOfLaterGeometry() throws {
        let entries = (0..<12).map { index in
            PaletteEntry(color: WidgetColor(id: "custom-\(index)", red: UInt8(index), green: 11, blue: 22),
                         nameKey: "custom.\(index)", fallbackName: "Custom \(index)")
        }
        let model = CanvasViewModel(configuration: PaletteConfiguration(entries: entries))
        let page = CanvasMetrics(size: CGSize(width: 320, height: 600), entryCount: entries.count,
                                 requestedPage: 1)
        let slot = try XCTUnwrap(page.slots.first)
        let token = UUID()
        XCTAssertTrue(model.begin(token: token, at: center(slot.rect), location: center(slot.rect), in: page))
        XCTAssertEqual(model.session?.widget.color, entries[slot.index].color)

        let resized = CanvasMetrics(size: CGSize(width: 1024, height: 1300), entryCount: entries.count)
        XCTAssertTrue(model.end(token: token, at: center(resized.canvas), in: resized))
        XCTAssertEqual(model.presentation(in: resized).items.first?.widget.color, entries[slot.index].color)
    }

    @MainActor
    func testHistoryNavigationInvalidatesGesturesAndPreservesRedoUntilAcceptedChange() {
        let model = CanvasViewModel(configuration: .standard)
        let source = center(metrics.slots[0].rect)
        XCTAssertFalse(model.canUndo)
        model.activate(entryAt: 0, in: metrics)
        let first = model.layout
        model.activate(entryAt: 1, in: metrics)
        let second = model.layout
        XCTAssertTrue(model.canUndo)
        XCTAssertTrue(model.undo())
        XCTAssertEqual(model.layout, first)
        XCTAssertTrue(model.canRedo)

        let canceled = UUID()
        XCTAssertTrue(model.begin(token: canceled, at: source, location: source, in: metrics))
        model.move(token: canceled, to: center(metrics.canvas))
        XCTAssertTrue(model.canRedo)
        model.cancel(token: canceled)
        XCTAssertEqual(model.layout, first)
        XCTAssertTrue(model.canRedo)

        let outside = UUID()
        XCTAssertTrue(model.begin(token: outside, at: source, location: source, in: metrics))
        XCTAssertFalse(model.end(token: outside, at: source, in: metrics))
        XCTAssertTrue(model.canRedo)

        let stale = UUID()
        XCTAssertTrue(model.begin(token: stale, at: source, location: center(metrics.canvas), in: metrics))
        XCTAssertTrue(model.redo())
        XCTAssertEqual(model.layout, second)
        XCTAssertNil(model.session)
        XCTAssertFalse(model.end(token: stale, at: center(metrics.canvas), in: metrics))

        XCTAssertTrue(model.reset())
        XCTAssertTrue(model.layout.isEmpty)
        let emptyDrag = UUID()
        XCTAssertTrue(model.begin(token: emptyDrag, at: source, location: center(metrics.canvas), in: metrics))
        XCTAssertFalse(model.reset())
        XCTAssertNil(model.session)
        XCTAssertFalse(model.end(token: emptyDrag, at: center(metrics.canvas), in: metrics))
        XCTAssertTrue(model.undo())
        XCTAssertEqual(model.layout, second)
        XCTAssertTrue(model.canRedo)
        XCTAssertTrue(model.undo())
        XCTAssertEqual(model.layout, first)
        XCTAssertTrue(model.canRedo)

        let next = UUID()
        XCTAssertTrue(model.begin(token: next, at: source, location: source, in: metrics))
        model.move(token: emptyDrag, to: center(metrics.canvas))
        model.cancel(token: stale)
        XCTAssertFalse(model.end(token: stale, at: center(metrics.canvas), in: metrics))
        XCTAssertEqual(model.session?.token, next)
        XCTAssertTrue(model.end(token: next, at: CGPoint(x: metrics.canvas.maxX, y: metrics.canvas.midY), in: metrics))
        XCTAssertFalse(model.canRedo)
        XCTAssertTrue(model.undo())
        XCTAssertEqual(model.layout, first)
    }

    @MainActor
    func testUnavailableNavigationStillCancelsActiveGestureAndDuplicateIDIsRejected() {
        let identity = UUID()
        let model = CanvasViewModel(configuration: .standard, makeID: { identity })
        let source = center(metrics.slots[0].rect)
        let token = UUID()
        XCTAssertTrue(model.begin(token: token, at: source, location: source, in: metrics))
        XCTAssertFalse(model.undo())
        XCTAssertNil(model.session)
        XCTAssertFalse(model.end(token: token, at: center(metrics.canvas), in: metrics))

        let next = UUID()
        XCTAssertTrue(model.begin(token: next, at: source, location: source, in: metrics))
        XCTAssertFalse(model.redo())
        XCTAssertNil(model.session)
        model.activate(entryAt: 0, in: metrics)
        XCTAssertFalse(model.begin(token: UUID(), at: source, location: source, in: metrics))
        XCTAssertEqual(model.presentation(in: metrics).items.map(\.id), [identity])
    }

    @MainActor
    func testUnrepresentableCanvasAndChildSubdivisionCannotCommitInvisibleLayout() throws {
        let model = CanvasViewModel(configuration: .standard)
        let unavailable = CanvasMetrics(
            size: CGSize(width: CGFloat.greatestFiniteMagnitude, height: 800), entryCount: 5
        )
        model.activate(entryAt: 0, in: unavailable)
        XCTAssertTrue(model.layout.isEmpty)
        XCTAssertFalse(model.canUndo)

        let source = center(metrics.slots[0].rect)
        let invalid = UUID()
        XCTAssertTrue(model.begin(token: invalid, at: source, location: source, in: metrics))
        XCTAssertFalse(model.end(token: invalid, at: .zero, in: unavailable))
        XCTAssertTrue(model.layout.isEmpty)
        XCTAssertFalse(model.canUndo)

        model.activate(entryAt: 0, in: metrics)
        let second = UUID()
        XCTAssertTrue(model.begin(token: second, at: source, location: source, in: metrics))
        XCTAssertTrue(model.end(token: second, at: CGPoint(x: metrics.canvas.maxX, y: metrics.canvas.midY),
                                in: metrics))
        let committed = model.layout

        // The root and halves can be represented at this origin, but thirds cannot.
        let distant = CanvasMetrics(size: CGSize(width: CGFloat(1 << 54), height: 804), entryCount: 0)
        XCTAssertTrue(WidgetGeometry.isRepresentable(distant.canvas))
        XCTAssertEqual(committed.frames(in: distant.canvas).count, 2)
        let token = UUID()
        XCTAssertTrue(model.begin(token: token, at: source, location: source, in: metrics))
        let right = CGPoint(x: distant.canvas.maxX, y: distant.canvas.midY)
        let candidate = committed.dropping(try XCTUnwrap(model.session?.widget), at: distant.normalized(right))
        XCTAssertNotEqual(candidate, committed)
        XCTAssertTrue(candidate.frames(in: distant.canvas).isEmpty)
        model.move(token: token, to: right)
        let preview = model.presentation(in: distant)
        XCTAssertEqual(preview.items.filter { $0.phase == .committed }.count, 2)
        XCTAssertEqual(preview.items.last?.phase, .floating)
        XCTAssertFalse(model.end(token: token, at: right, in: distant))
        XCTAssertEqual(model.layout, committed)
        XCTAssertNil(model.session)
    }

    @MainActor
    func testEditModeOnlyAcceptsCommittedIdentityAndSuccessiveDeletion() throws {
        let model = CanvasViewModel(configuration: .standard)
        let initialMode = model.mode
        model.hold(id: UUID(), generation: initialMode.generation)
        XCTAssertEqual(model.mode, initialMode)
        model.activate(entryAt: 0, in: metrics)
        let first = try XCTUnwrap(model.presentation(in: metrics).items.first?.id)
        model.activate(entryAt: 0, in: metrics)
        let before = model.layout
        let items = model.presentation(in: metrics).items
        let second = try XCTUnwrap(items.first { $0.id != first }?.id)
        let browsing = model.mode
        XCTAssertFalse(model.delete(id: first, generation: browsing.generation))
        model.hold(id: first, generation: initialMode.generation)
        XCTAssertEqual(model.mode, browsing)
        model.hold(id: first, generation: browsing.generation)
        let editing = model.mode
        XCTAssertTrue(editing.isEditing)
        XCTAssertNotEqual(editing.generation, browsing.generation)
        XCTAssertTrue(model.presentation(in: metrics).canInteractWithTiles)
        model.hold(id: second, generation: editing.generation)
        XCTAssertEqual(model.mode, editing)
        XCTAssertFalse(model.delete(id: UUID(), generation: editing.generation))
        XCTAssertEqual(model.layout, before)
        XCTAssertTrue(model.delete(id: second, generation: editing.generation))
        XCTAssertEqual(model.presentation(in: metrics).items.map(\.id), [first])
        XCTAssertEqual(model.mode, editing)
        XCTAssertTrue(model.delete(id: first, generation: editing.generation))
        XCTAssertTrue(model.layout.isEmpty)
        XCTAssertTrue(model.presentation(in: metrics).showGreeting)
        XCTAssertFalse(model.mode.isEditing)
        XCTAssertNotEqual(model.mode.generation, editing.generation)
        XCTAssertTrue(model.undo())
        XCTAssertEqual(model.presentation(in: metrics).items.map(\.id), [first])
        XCTAssertTrue(model.undo())
        XCTAssertEqual(model.layout, before)
        XCTAssertTrue(model.redo())
        XCTAssertTrue(model.redo())
        XCTAssertTrue(model.layout.isEmpty)
    }

    @MainActor
    func testStaleEditingCallbacksCannotDeleteRestoredWidgetOrDismissNewMode() throws {
        let model = CanvasViewModel(configuration: .standard)
        model.activate(entryAt: 0, in: metrics)
        let first = try XCTUnwrap(model.presentation(in: metrics).items.first?.id)
        model.hold(id: first, generation: model.mode.generation)
        let a = model.mode.generation
        model.dismiss(generation: a)
        model.hold(id: first, generation: model.mode.generation)
        let b = model.mode
        model.hold(id: first, generation: a)
        model.dismiss(generation: a)
        XCTAssertFalse(model.delete(id: first, generation: a))
        XCTAssertEqual(model.mode, b)
        XCTAssertTrue(model.delete(id: first, generation: b.generation))
        XCTAssertTrue(model.undo())
        XCTAssertTrue(model.canRedo)
        model.hold(id: first, generation: model.mode.generation)
        let c = model.mode
        model.dismiss(generation: b.generation)
        XCTAssertFalse(model.delete(id: first, generation: b.generation))
        XCTAssertEqual(model.mode, c)
        XCTAssertTrue(model.canRedo)
        XCTAssertTrue(model.redo())
        XCTAssertTrue(model.layout.isEmpty)
        XCTAssertFalse(model.mode.isEditing)
    }

    @MainActor
    func testPaletteAndMatchingDragEventsRotateGenerationWithoutStaleMutation() throws {
        let model = CanvasViewModel(configuration: .standard)
        model.activate(entryAt: 0, in: metrics)
        let first = try XCTUnwrap(model.presentation(in: metrics).items.first?.id)
        model.hold(id: first, generation: model.mode.generation)
        let edit = model.mode
        let source = center(metrics.slots[1].rect)
        let token = UUID()
        XCTAssertFalse(model.begin(token: token, at: .zero, location: source, in: metrics))
        XCTAssertEqual(model.mode, edit)
        XCTAssertTrue(model.begin(token: token, at: source, location: source, in: metrics))
        let dragging = model.mode
        XCTAssertFalse(dragging.isEditing)
        XCTAssertNotEqual(dragging, edit)
        XCTAssertFalse(model.presentation(in: metrics).canInteractWithTiles)
        model.hold(id: first, generation: dragging.generation)
        model.dismiss(generation: edit.generation)
        XCTAssertFalse(model.delete(id: first, generation: edit.generation))
        model.move(token: token, to: center(metrics.canvas))
        model.cancel(token: UUID())
        XCTAssertFalse(model.end(token: UUID(), at: source, in: metrics))
        XCTAssertEqual(model.mode, dragging)
        model.cancel(token: token)
        let canceled = model.mode
        XCTAssertNotEqual(canceled, dragging)
        model.hold(id: first, generation: dragging.generation)
        XCTAssertEqual(model.mode, canceled)
        model.hold(id: first, generation: canceled.generation)
        let reentered = model.mode
        model.cancel(token: token)
        XCTAssertFalse(model.end(token: token, at: source, in: metrics))
        XCTAssertFalse(model.delete(id: first, generation: edit.generation))
        model.hold(id: first, generation: edit.generation)
        model.dismiss(generation: edit.generation)
        XCTAssertEqual(model.mode, reentered)
        model.activate(entryAt: 1, in: metrics)
        XCTAssertFalse(model.mode.isEditing)
        XCTAssertEqual(model.presentation(in: metrics).items.count, 2)
        XCTAssertNotEqual(model.mode, reentered)
    }

    @MainActor
    func testHistoryNavigationAndMatchedDropInvalidateEditingAndBrowsingTokens() throws {
        let model = CanvasViewModel(configuration: .standard)
        let source = center(metrics.slots[0].rect)
        let token = UUID()
        let browsing = model.mode
        XCTAssertTrue(model.begin(token: token, at: source, location: source, in: metrics))
        let drag = model.mode
        XCTAssertTrue(model.end(token: token, at: center(metrics.canvas), in: metrics))
        let first = try XCTUnwrap(model.presentation(in: metrics).items.first?.id)
        XCTAssertNotEqual(model.mode, drag)
        model.hold(id: first, generation: browsing.generation)
        XCTAssertFalse(model.mode.isEditing)
        model.hold(id: first, generation: model.mode.generation)
        let editing = model.mode
        XCTAssertFalse(model.redo())
        XCTAssertFalse(model.mode.isEditing)
        XCTAssertNotEqual(model.mode, editing)
        model.hold(id: first, generation: model.mode.generation)
        XCTAssertTrue(model.reset())
        XCTAssertTrue(model.undo())
        model.hold(id: first, generation: model.mode.generation)
        let restored = model.mode
        XCTAssertFalse(model.delete(id: first, generation: editing.generation))
        model.dismiss(generation: editing.generation)
        XCTAssertEqual(model.mode, restored)
        XCTAssertTrue(model.canRedo)
    }

    private func center(_ rect: CGRect) -> CGPoint {
        CGPoint(x: rect.midX, y: rect.midY)
    }
}
