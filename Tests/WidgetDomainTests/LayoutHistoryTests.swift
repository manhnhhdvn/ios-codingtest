import CoreGraphics
import Foundation
import XCTest
import WidgetDomain

final class LayoutHistoryTests: XCTestCase {
    func testCommitUndoRedoResetAndBranchPreserveValues() {
        var history = LayoutHistory()
        let empty = history.current
        let widget = Widget(id: UUID(), color: .skyBlue)
        let first = empty.dropping(widget, at: .zero)
        let second = first.dropping(Widget(id: UUID(), color: .hotPink), at: CGPoint(x: 1, y: 0.5))

        XCTAssertFalse(history.reset())
        XCTAssertFalse(history.canUndo)
        XCTAssertFalse(history.canRedo)
        XCTAssertTrue(history.commit(first))
        XCTAssertTrue(history.undo())
        XCTAssertTrue(history.canRedo)
        XCTAssertFalse(history.reset())
        XCTAssertTrue(history.canRedo)
        XCTAssertTrue(history.redo())
        XCTAssertTrue(history.commit(second))
        XCTAssertTrue(history.undo())
        XCTAssertEqual(history.current, first)
        XCTAssertFalse(history.commit(first))
        XCTAssertTrue(history.canRedo)
        XCTAssertTrue(history.redo())
        XCTAssertEqual(history.current, second)

        XCTAssertTrue(history.reset())
        XCTAssertEqual(history.current, empty)
        XCTAssertFalse(history.reset())
        XCTAssertTrue(history.undo())
        XCTAssertEqual(history.current, second)
        XCTAssertTrue(history.redo())
        XCTAssertEqual(history.current, empty)
        XCTAssertTrue(history.undo())

        let branch = second.dropping(Widget(id: UUID(), color: .limeGreen), at: .zero)
        XCTAssertTrue(history.commit(branch))
        XCTAssertFalse(history.canRedo)
        XCTAssertEqual(history.current, branch)
        XCTAssertTrue(history.undo())
        XCTAssertEqual(history.current, second)
    }

    func testDeletionHistoryPreservesIdentityAndNoOpKeepsRedo() {
        var history = LayoutHistory()
        let first = Widget(id: UUID(), color: .skyBlue)
        let second = Widget(id: UUID(), color: .skyBlue)
        let initial = history.current.dropping(first, at: .zero)
            .dropping(second, at: CGPoint(x: 1, y: 0.5))
        XCTAssertTrue(history.commit(initial))
        let removed = initial.removing(id: second.id)
        XCTAssertTrue(history.commit(removed))
        XCTAssertTrue(history.undo())
        XCTAssertEqual(history.current, initial)
        XCTAssertFalse(history.commit(initial.removing(id: UUID())))
        XCTAssertTrue(history.canRedo)
        XCTAssertTrue(history.redo())
        XCTAssertEqual(history.current, removed)
        XCTAssertTrue(history.undo())
        let branch = initial.removing(id: first.id)
        XCTAssertTrue(history.commit(branch))
        XCTAssertFalse(history.canRedo)
        XCTAssertEqual(history.current.frames(in: CGRect(x: 0, y: 0, width: 1, height: 1)).map(\.widget), [second])
    }

    func testHistoryRetainsOnlyLatestFiftyPreviousSnapshots() {
        var history = LayoutHistory()
        var snapshots = [history.current]

        for _ in 0..<55 {
            let widget = Widget(id: UUID(), color: .vibrantOrange)
            let snapshot = WidgetLayout().dropping(widget, at: .zero)
            snapshots.append(snapshot)
            XCTAssertTrue(history.commit(snapshot))
        }

        XCTAssertEqual(LayoutHistory.limit, 50)
        for index in stride(from: 54, through: 5, by: -1) {
            XCTAssertTrue(history.undo())
            XCTAssertEqual(history.current, snapshots[index])
        }
        XCTAssertFalse(history.canUndo)
        XCTAssertFalse(history.undo())

        for index in 6...55 {
            XCTAssertTrue(history.redo())
            XCTAssertEqual(history.current, snapshots[index])
        }
        XCTAssertFalse(history.redo())
        XCTAssertFalse(history.canRedo)
    }
}
