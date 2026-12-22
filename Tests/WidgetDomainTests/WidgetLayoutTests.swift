import CoreGraphics
import Foundation
import XCTest
@testable import WidgetDomain

final class WidgetLayoutTests: XCTestCase {
    private let unit = CGRect(x: 0, y: 0, width: 1, height: 1)
    private let tolerance: CGFloat = 1e-9

    func testEmptyAndFirstDropFillCanvas() {
        let empty = WidgetLayout()
        XCTAssertNil(empty.root)
        XCTAssertTrue(empty.isEmpty)
        XCTAssertTrue(empty.frames(in: unit).isEmpty)

        let blue = widget(1)
        let layout = drop(blue, at: CGPoint(x: 0.7, y: 0.1), into: empty)
        XCTAssertEqual(layout.root, .leaf(blue))
        XCTAssertFalse(layout.isEmpty)
        assertFrame(of: blue, in: layout, equals: unit)
        XCTAssertNil(empty.root)
    }

    func testFourEdgesDetermineAxisAndChildOrder() {
        let blue = widget(1)
        let pink = widget(2, .hotPink)
        let initial = drop(blue, at: CGPoint(x: 0.5, y: 0.5))
        let cases: [(CGPoint, LayoutNode)] = [
            (CGPoint(x: 0.01, y: 0.5), .group(.horizontal, [.leaf(pink), .leaf(blue)])),
            (CGPoint(x: 0.99, y: 0.5), .group(.horizontal, [.leaf(blue), .leaf(pink)])),
            (CGPoint(x: 0.5, y: 0.01), .group(.vertical, [.leaf(pink), .leaf(blue)])),
            (CGPoint(x: 0.5, y: 0.99), .group(.vertical, [.leaf(blue), .leaf(pink)]))
        ]
        for (point, expected) in cases {
            XCTAssertEqual(drop(pink, at: point, into: initial).root, expected)
        }
    }

    func testCenterCornersAndTiePriority() {
        let blue = widget(1)
        let pink = widget(2, .hotPink)
        let initial = drop(blue, at: .zero)
        let afterVertically = LayoutNode.group(.vertical, [.leaf(blue), .leaf(pink)])
        let beforeVertically = LayoutNode.group(.vertical, [.leaf(pink), .leaf(blue)])
        let afterHorizontally = LayoutNode.group(.horizontal, [.leaf(blue), .leaf(pink)])
        let cases: [(CGPoint, LayoutNode)] = [
            (CGPoint(x: 0.5, y: 0.5), afterVertically),
            (CGPoint(x: 0.5 + 2e-13, y: 0.5), afterVertically),
            (CGPoint(x: 0.5 + 2e-10, y: 0.5), afterHorizontally),
            (CGPoint(x: 0, y: 1), afterVertically),
            (CGPoint(x: 1, y: 1), afterVertically),
            (CGPoint(x: 1, y: 0), afterHorizontally),
            (CGPoint(x: 0, y: 0), beforeVertically),
            (CGPoint(x: 0.75, y: 0.25), afterHorizontally),
            (CGPoint(x: 0.25, y: 0.25), beforeVertically)
        ]
        for (point, expected) in cases {
            XCTAssertEqual(drop(pink, at: point, into: initial).root, expected, "\(point)")
        }
    }

    func testSameAxisRedistributesAllThreeSiblingsEqually() {
        let blue = widget(1)
        let pink = widget(2, .hotPink)
        let yellow = widget(3, .brightYellow)
        let initial = drop(blue, at: .zero)
        let two = drop(pink, at: CGPoint(x: 0.98, y: 0.5), into: initial)
        let three = drop(yellow, at: CGPoint(x: 0.51, y: 0.5), into: two)

        XCTAssertEqual(three.root, .group(.horizontal, [.leaf(blue), .leaf(yellow), .leaf(pink)]))
        for (index, widget) in [blue, yellow, pink].enumerated() {
            assertFrame(of: widget, in: three, equals:
                CGRect(x: CGFloat(index) / 3, y: 0, width: 1.0 / 3, height: 1))
        }
        assertFrame(of: pink, in: two, equals: CGRect(x: 0.5, y: 0, width: 0.5, height: 1))
    }

    func testReferenceSequenceAndOppositeAxisNesting() {
        let layouts = referenceLayouts()
        let blue = widget(1)
        let pink = widget(2, .hotPink)
        let yellow = widget(3, .brightYellow)
        let lime = widget(4, .limeGreen)
        let orange = widget(5, .vibrantOrange)
        let secondBlue = widget(6)

        XCTAssertEqual(layouts[2].root, .group(.horizontal, [
            .leaf(blue), .group(.vertical, [.leaf(pink), .leaf(yellow)])
        ]))
        XCTAssertEqual(layouts[3].root, .group(.horizontal, [
            .leaf(blue), .group(.vertical, [.leaf(pink), .leaf(lime), .leaf(yellow)])
        ]))
        XCTAssertEqual(layouts[5].root, .group(.horizontal, [
            .leaf(blue),
            .group(.vertical, [
                .leaf(pink),
                .group(.horizontal, [.leaf(orange), .leaf(secondBlue), .leaf(lime)]),
                .leaf(yellow)
            ])
        ]))
        let final = layouts[5]
        XCTAssertEqual(final.frames(in: unit).map(\.id), [
            blue.id, pink.id, orange.id, secondBlue.id, lime.id, yellow.id
        ])
        assertFrame(of: blue, in: final, equals: CGRect(x: 0, y: 0, width: 0.5, height: 1))
        assertFrame(of: pink, in: final, equals: CGRect(x: 0.5, y: 0, width: 0.5, height: 1.0 / 3))
        assertFrame(of: yellow, in: final, equals: CGRect(x: 0.5, y: 2.0 / 3, width: 0.5, height: 1.0 / 3))
        for (index, widget) in [orange, secondBlue, lime].enumerated() {
            assertFrame(of: widget, in: final, equals:
                CGRect(x: 0.5 + CGFloat(index) / 6, y: 1.0 / 3, width: 1.0 / 6, height: 1.0 / 3))
        }
        XCTAssertEqual(final.frames(in: unit).filter { $0.widget.color == .skyBlue }.count, 2)
        XCTAssertNotEqual(blue.id, secondBlue.id)
        XCTAssertEqual(final.dropping(Widget(id: blue.id, color: .vibrantOrange), at: .zero), final)
    }

    func testExactSeamsAndOuterBoundarySelectFollowingSibling() {
        let layouts = referenceLayouts()
        let added = widget(7, .hotPink)
        let blue = widget(1)
        let pink = widget(2, .hotPink)
        let yellow = widget(3, .brightYellow)

        let columns = drop(added, at: CGPoint(x: 0.5, y: 0.5), into: layouts[1])
        XCTAssertEqual(columns.root, .group(.horizontal, [.leaf(blue), .leaf(added), .leaf(pink)]))

        let corner = drop(added, at: CGPoint(x: 0.5, y: 0.5), into: layouts[2])
        XCTAssertEqual(corner.root, .group(.horizontal, [
            .leaf(blue), .group(.vertical, [.leaf(pink), .leaf(added), .leaf(yellow)])
        ]))

        let outer = drop(added, at: CGPoint(x: 1, y: 1), into: layouts[2])
        XCTAssertEqual(outer.root, .group(.horizontal, [
            .leaf(blue), .group(.vertical, [.leaf(pink), .leaf(yellow), .leaf(added)])
        ]))

        let outerRight = drop(added, at: CGPoint(x: 1, y: 0.2), into: layouts[2])
        XCTAssertEqual(outerRight.root, .group(.horizontal, [
            .leaf(blue), .group(.vertical, [.group(.horizontal, [.leaf(pink), .leaf(added)]), .leaf(yellow)])
        ]))
    }

    func testThirdsSeamsAndFractionalCenterTies() {
        let layouts = referenceLayouts()
        let blue = widget(1)
        let pink = widget(2, .hotPink)
        let yellow = widget(3, .brightYellow)
        let lime = widget(4, .limeGreen)
        let added = widget(7)
        let threeRows = layouts[3]

        let seam = drop(added, at: CGPoint(x: 0.75, y: 1.0 / 3), into: threeRows)
        XCTAssertEqual(seam.root, .group(.horizontal, [
            .leaf(blue), .group(.vertical, [.leaf(pink), .leaf(added), .leaf(lime), .leaf(yellow)])
        ]))

        let centerTopThird = drop(added, at: CGPoint(x: 0.75, y: 1.0 / 6), into: threeRows)
        XCTAssertEqual(centerTopThird, seam)

        let centerMiddleThird = drop(added, at: CGPoint(x: 0.75, y: 0.5), into: threeRows)
        XCTAssertEqual(centerMiddleThird.root, .group(.horizontal, [
            .leaf(blue), .group(.vertical, [.leaf(pink), .leaf(lime), .leaf(added), .leaf(yellow)])
        ]))

        let nested = layouts[5]
        let orange = widget(5, .vibrantOrange)
        let secondBlue = widget(6)
        let nestedSeam = drop(added, at: CGPoint(x: 2.0 / 3, y: 0.5), into: nested)
        XCTAssertEqual(nestedSeam.root, .group(.horizontal, [
            .leaf(blue), .group(.vertical, [
                .leaf(pink),
                .group(.horizontal, [.leaf(orange), .leaf(added), .leaf(secondBlue), .leaf(lime)]),
                .leaf(yellow)
            ])
        ]))
    }

    func testInvalidPointsAndDuplicateIdentityLeaveStateUnchanged() {
        let empty = WidgetLayout()
        let original = drop(widget(1), at: .zero)
        let candidate = widget(2, .hotPink)
        let invalid: [CGPoint] = [
            CGPoint(x: -0.001, y: 0.5), CGPoint(x: 0.5, y: -0.001),
            CGPoint(x: 1.001, y: 1), CGPoint(x: 1, y: 1.001),
            CGPoint(x: CGFloat.nan, y: 0.5), CGPoint(x: 0.5, y: CGFloat.nan),
            CGPoint(x: CGFloat.infinity, y: 0.5), CGPoint(x: 0.5, y: -CGFloat.infinity)
        ]
        for point in invalid {
            XCTAssertEqual(empty.dropping(candidate, at: point), empty)
            XCTAssertEqual(original.dropping(candidate, at: point), original)
        }
        XCTAssertEqual(original.dropping(Widget(id: widget(1).id, color: .hotPink), at: .zero), original)
    }

    func testInvalidCanvasAndCollapsedChildRejectAllFrames() {
        let layouts = referenceLayouts()
        let single = layouts[0]
        let invalid: [CGRect] = [
            .zero, .null, .infinite,
            CGRect(x: 0, y: 0, width: -10, height: 10),
            CGRect(x: 0, y: 0, width: 10, height: -10),
            CGRect(x: 0, y: 0, width: 10, height: 0),
            CGRect(x: 0, y: 0, width: CGFloat.nan, height: 10),
            CGRect(x: 0, y: 0, width: 10, height: CGFloat.infinity),
            CGRect(x: CGFloat.infinity, y: 0, width: 1, height: 1),
            CGRect(x: 0, y: CGFloat.nan, width: 1, height: 1),
            CGRect(x: CGFloat.greatestFiniteMagnitude, y: 0, width: CGFloat.greatestFiniteMagnitude, height: 1),
            CGRect(x: 0, y: CGFloat(1 << 52), width: 1, height: 0.25),
            CGRect(x: CGFloat(1 << 52), y: 0, width: 1.5, height: 1)
        ]
        for rect in invalid {
            XCTAssertFalse(WidgetGeometry.isRepresentable(rect), "\(rect)")
            XCTAssertTrue(single.frames(in: rect).isEmpty, "\(rect)")
            XCTAssertTrue(layouts[5].frames(in: rect).isEmpty, "\(rect)")
        }

        let two = layouts[1]
        let three = drop(widget(7), at: CGPoint(x: 0.99, y: 0.5), into: two)
        let wideOrigin = CGRect(x: CGFloat(1 << 52), y: 0, width: 2, height: 1)
        XCTAssertTrue(WidgetGeometry.isRepresentable(wideOrigin))
        assertGeometry(two, in: wideOrigin)
        XCTAssertTrue(three.frames(in: wideOrigin).isEmpty)
        // Positive but unequal rounded widths are also unrepresentable subdivisions.
        let unequal = CGRect(x: CGFloat(1 << 52), y: 0, width: 4, height: 1)
        XCTAssertTrue(three.frames(in: unequal).isEmpty)

        let nested = layouts[5]
        let largeVerticalOrigin = CGRect(x: 0, y: CGFloat(1 << 52), width: 6, height: 2)
        XCTAssertTrue(nested.frames(in: largeVerticalOrigin).isEmpty)
    }

    func testHugeSpanDoesNotOverflowAndTranslatedNonSquareCanvas() {
        let layouts = referenceLayouts()
        let three = drop(widget(7), at: CGPoint(x: 0.99, y: 0.5), into: layouts[1])
        let huge = CGRect(x: 0, y: -15, width: CGFloat.greatestFiniteMagnitude * 0.75, height: 30)
        assertGeometry(three, in: huge)
        XCTAssertEqual(three.frames(in: huge).count, 3)
        for item in three.frames(in: huge) {
            XCTAssertEqual(item.rect.width / huge.width, 1.0 / 3, accuracy: tolerance)
        }

        let layout = layouts[5]
        let translated = CGRect(x: -37.5, y: 91.25, width: 240, height: 450)
        assertGeometry(layout, in: translated)
        for (normalFrame, actualFrame) in zip(layout.frames(in: unit), layout.frames(in: translated)) {
            let expected = CGRect(
                x: translated.minX + normalFrame.rect.minX * translated.width,
                y: translated.minY + normalFrame.rect.minY * translated.height,
                width: normalFrame.rect.width * translated.width,
                height: normalFrame.rect.height * translated.height
            )
            XCTAssertEqual(actualFrame.id, normalFrame.id)
            assertRect(actualFrame.rect, equals: expected)
        }
    }

    func testPreviewRecomputesFromCommittedStateAndDropIsDeterministic() {
        let committed = drop(widget(1), at: .zero)
        let snapshot = committed
        let candidate = widget(2, .hotPink)
        let right = drop(candidate, at: CGPoint(x: 0.95, y: 0.5), into: committed)
        let bottom = drop(candidate, at: CGPoint(x: 0.5, y: 0.95), into: committed)
        let outside = committed.dropping(candidate, at: CGPoint(x: 0.5, y: 1.01))
        let insideAgain = drop(candidate, at: CGPoint(x: 0.95, y: 0.5), into: committed)

        XCTAssertNotEqual(right, bottom)
        XCTAssertEqual(outside, committed)
        XCTAssertEqual(insideAgain, right)
        XCTAssertEqual(committed, snapshot)
        XCTAssertEqual(committed.frames(in: unit).count, 1)
        XCTAssertEqual(right.frames(in: unit).map(\.id), [widget(1).id, candidate.id])
    }

    func testMinimumSizePreventsFurtherSubdivisionOnEitherAxis() {
        for axis in [SplitAxis.horizontal, .vertical] {
            let point = axis == .horizontal ? CGPoint(x: 1, y: 0.5) : CGPoint(x: 0.5, y: 1)
            var layout = drop(widget(1), at: .zero)
            for index in 2...12 {
                layout = drop(widget(index), at: point, into: layout)
            }
            let frames = layout.frames(in: unit)
            XCTAssertEqual(frames.count, 12)
            for item in frames {
                let length = axis == .horizontal ? item.rect.width : item.rect.height
                XCTAssertEqual(length, 1.0 / 12, accuracy: tolerance)
            }
            XCTAssertEqual(layout.dropping(widget(13), at: point), layout)
        }
    }

    func testRedistributionCannotShrinkExistingNestedWidgetBelowMinimum() {
        var layout = referenceLayouts()[5]
        for index in 7...9 {
            layout = drop(widget(index), at: CGPoint(x: 1, y: 0.5), into: layout)
        }
        XCTAssertEqual(layout.frames(in: unit).count, 9)
        let minimumWidth = layout.frames(in: unit).map(\.rect.width).min()
        XCTAssertEqual(minimumWidth ?? 0, 1.0 / 12, accuracy: tolerance)
        // A third root column would narrow the existing six nested columns to 1/18.
        XCTAssertEqual(layout.dropping(widget(10), at: CGPoint(x: 0.49, y: 0.5)), layout)
        XCTAssertEqual(layout.dropping(widget(10), at: CGPoint(x: 1, y: 0.5)), layout)
    }

    func testGeneratedSequencesPreserveIdentityAndGeometry() {
        let colors = WidgetColor.referenceColors
        for seed in 1...8 {
            var state = UInt64(seed)
            var layout = WidgetLayout()
            for index in 1...100 {
                let candidate = widget(index, colors[index % colors.count])
                state = state &* 6364136223846793005 &+ 1
                let x = CGFloat((state >> 32) % 101) / 100
                state = state &* 6364136223846793005 &+ 1
                let y = CGFloat((state >> 32) % 101) / 100
                let point = CGPoint(x: x, y: y)
                let before = layout
                let oldIDs = Set(before.frames(in: unit).map(\.id))
                let updated = before.dropping(candidate, at: point)
                XCTAssertEqual(before.dropping(candidate, at: point), updated)

                let newIDs = Set(updated.frames(in: unit).map(\.id))
                XCTAssertTrue(oldIDs.isSubset(of: newIDs))
                if updated != before {
                    XCTAssertEqual(newIDs, oldIDs.union([candidate.id]))
                } else {
                    XCTAssertEqual(newIDs, oldIDs)
                }
                assertGeometry(updated, minimumSize: true)
                assertGeometry(updated, in: CGRect(x: -13, y: 22, width: 123, height: 456))
                layout = updated
            }
        }
    }

    func testRemovalOfAbsentAndLastWidget() {
        let empty = WidgetLayout()
        let blue = widget(1)
        let single = drop(blue, at: .zero)
        XCTAssertEqual(empty.removing(id: blue.id), empty)
        XCTAssertEqual(single.removing(id: widget(2).id), single)
        XCTAssertEqual(single.removing(id: blue.id), empty)
        XCTAssertFalse(single.isEmpty)
    }

    func testRemovalRedistributesFirstMiddleOrLastSiblingAndKeepsRepeatedColorIDs() {
        var layout = drop(widget(1), at: .zero)
        for index in 2...4 {
            layout = drop(widget(index), at: CGPoint(x: 1, y: 0.5), into: layout)
        }
        for removed in 1...4 {
            let result = layout.removing(id: widget(removed).id)
            let survivors = (1...4).filter { $0 != removed }.map { widget($0) }
            XCTAssertEqual(result.frames(in: unit).map(\.widget), survivors)
            for (index, survivor) in survivors.enumerated() {
                assertFrame(of: survivor, in: result, equals:
                    CGRect(x: CGFloat(index) / 3, y: 0, width: 1.0 / 3, height: 1))
            }
            assertGeometry(result, minimumSize: true)
        }
        XCTAssertEqual(layout.frames(in: unit).count, 4)
    }

    func testRemovalCollapsesNestedAndRootGroups() {
        let original = referenceLayouts()[5]
        let twoMiddle = original.removing(id: widget(6).id)
        let oneMiddle = twoMiddle.removing(id: widget(5).id)
        XCTAssertEqual(oneMiddle.root, .group(.horizontal, [
            .leaf(widget(1)), .group(.vertical, [
                .leaf(widget(2, .hotPink)), .leaf(widget(4, .limeGreen)), .leaf(widget(3, .brightYellow))
            ])
        ]))
        let remaining = oneMiddle.removing(id: widget(1).id)
        XCTAssertEqual(remaining.root, .group(.vertical, [
            .leaf(widget(2, .hotPink)), .leaf(widget(4, .limeGreen)), .leaf(widget(3, .brightYellow))
        ]))
        assertGeometry(remaining, minimumSize: true)
    }

    func testRemovalPreservesEqualPartitionBoundariesAcrossCollapsedAxes() {
        var layout = drop(widget(1), at: .zero)
        layout = drop(widget(2), at: CGPoint(x: 1, y: 0.5), into: layout)
        layout = drop(widget(3), at: CGPoint(x: 0.25, y: 1), into: layout)
        layout = drop(widget(4), at: CGPoint(x: 0.75, y: 1), into: layout)
        for index in 5...9 {
            layout = drop(widget(index), at: CGPoint(x: 0.499, y: 0.25), into: layout)
        }
        for index in 10...14 {
            layout = drop(widget(index), at: CGPoint(x: 1, y: 0.25), into: layout)
        }
        let removed = layout.removing(id: widget(4).id)
        guard case let .group(.horizontal, children)? = removed.root,
              case let .group(.horizontal, right)? = children.last else {
            return XCTFail("Expected retained horizontal partition")
        }
        XCTAssertEqual(children.count, 2)
        XCTAssertEqual(right.count, 6)
        XCTAssertEqual(removed.frames(in: unit).filter { $0.rect.maxX <= 0.5 + tolerance },
                       layout.frames(in: unit).filter { $0.rect.maxX <= 0.5 + tolerance })
        assertGeometry(removed, minimumSize: true, permitsSameAxis: true)
        XCTAssertEqual(removed.dropping(widget(15), at: CGPoint(x: 1, y: 0.5)), removed)
        let perpendicular = drop(widget(15), at: CGPoint(x: 0.99, y: 1), into: removed, permitsSameAxis: true)
        assertGeometry(perpendicular, minimumSize: true, permitsSameAxis: true)
        let five = removed.removing(id: widget(14).id)
        let sixAgain = drop(widget(16), at: CGPoint(x: 1, y: 0.5), into: five, permitsSameAxis: true)
        XCTAssertEqual(sixAgain.frames(in: unit).count, removed.frames(in: unit).count)
        assertGeometry(sixAgain, minimumSize: true, permitsSameAxis: true)
    }

    func testGeneratedMixedSequencesPreserveOrderGeometryAndNonshrinkingSurvivors() {
        for seed in 1...8 {
            var random = UInt64(seed)
            var layout = WidgetLayout()
            for index in 1...120 {
                random = random &* 6364136223846793005 &+ 1
                let before = layout.frames(in: unit)
                if !before.isEmpty, (random >> 32) % 3 == 0 {
                    let victim = before[Int((random >> 40) % UInt64(before.count))]
                    let result = layout.removing(id: victim.id)
                    let after = result.frames(in: unit)
                    let survivors = before.filter { $0.id != victim.id }
                    XCTAssertEqual(after.map(\.widget), survivors.map(\.widget))
                    XCTAssertEqual(result, layout.removing(id: victim.id))
                    for (old, new) in zip(survivors, after) {
                        XCTAssertGreaterThanOrEqual(new.rect.width + tolerance, old.rect.width)
                        XCTAssertGreaterThanOrEqual(new.rect.height + tolerance, old.rect.height)
                    }
                    layout = result
                } else {
                    let x = CGFloat((random >> 32) % 101) / 100
                    random = random &* 6364136223846793005 &+ 1
                    let y = CGFloat((random >> 32) % 101) / 100
                    layout = layout.dropping(widget(index), at: CGPoint(x: x, y: y))
                }
                if !layout.isEmpty {
                    assertGeometry(layout, minimumSize: true, permitsSameAxis: true)
                }
            }
        }
    }

    private func referenceLayouts() -> [WidgetLayout] {
        let steps: [(Widget, CGPoint)] = [
            (widget(1), CGPoint(x: 0.5, y: 0.5)),
            (widget(2, .hotPink), CGPoint(x: 0.95, y: 0.5)),
            (widget(3, .brightYellow), CGPoint(x: 0.75, y: 0.9)),
            (widget(4, .limeGreen), CGPoint(x: 0.75, y: 0.51)),
            (widget(5, .vibrantOrange), CGPoint(x: 0.53, y: 0.5)),
            (widget(6), CGPoint(x: 0.77, y: 0.5))
        ]
        var result: [WidgetLayout] = []
        var layout = WidgetLayout()
        for (widget, point) in steps {
            layout = drop(widget, at: point, into: layout)
            result.append(layout)
        }
        return result
    }

    private func widget(_ number: Int, _ color: WidgetColor = .skyBlue) -> Widget {
        Widget(id: UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, UInt8(number))), color: color)
    }

    private func drop(
        _ widget: Widget,
        at point: CGPoint,
        into layout: WidgetLayout = WidgetLayout(), permitsSameAxis: Bool = false,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> WidgetLayout {
        let result = layout.dropping(widget, at: point)
        XCTAssertNotEqual(result, layout, "Expected drop to succeed at \(point)", file: file, line: line)
        XCTAssertEqual(result.frames(in: unit).count, layout.frames(in: unit).count + 1, file: file, line: line)
        assertGeometry(result, minimumSize: true, permitsSameAxis: permitsSameAxis, file: file, line: line)
        return result
    }

    private func assertFrame(
        of widget: Widget, in layout: WidgetLayout, equals expected: CGRect,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        guard let item = layout.frames(in: unit).first(where: { $0.id == widget.id }) else {
            XCTFail("Missing widget \(widget.id)", file: file, line: line)
            return
        }
        XCTAssertEqual(item.widget, widget, file: file, line: line)
        assertRect(item.rect, equals: expected, file: file, line: line)
    }

    private func assertRect(
        _ actual: CGRect, equals expected: CGRect,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertEqual(actual.minX, expected.minX, accuracy: tolerance, file: file, line: line)
        XCTAssertEqual(actual.minY, expected.minY, accuracy: tolerance, file: file, line: line)
        XCTAssertEqual(actual.width, expected.width, accuracy: tolerance, file: file, line: line)
        XCTAssertEqual(actual.height, expected.height, accuracy: tolerance, file: file, line: line)
    }

    private func assertGeometry(
        _ layout: WidgetLayout, in canvas: CGRect? = nil, minimumSize: Bool = false,
        permitsSameAxis: Bool = false, file: StaticString = #filePath, line: UInt = #line
    ) {
        let canvas = canvas ?? unit
        let frames = layout.frames(in: canvas)
        XCTAssertFalse(frames.isEmpty, file: file, line: line)
        XCTAssertEqual(Set(frames.map(\.id)).count, frames.count, file: file, line: line)

        // Normalized measurements avoid an overflow when testing very large rectangles.
        let normalized = frames.map { item -> CGRect in
            let rect = item.rect
            XCTAssertTrue(rect.minX.isFinite && rect.minY.isFinite && rect.maxX.isFinite && rect.maxY.isFinite, file: file, line: line)
            XCTAssertTrue(rect.width.isFinite && rect.height.isFinite, file: file, line: line)
            XCTAssertGreaterThan(rect.width, 0, file: file, line: line)
            XCTAssertGreaterThan(rect.height, 0, file: file, line: line)
            return CGRect(x: (rect.minX - canvas.minX) / canvas.width,
                          y: (rect.minY - canvas.minY) / canvas.height,
                          width: rect.width / canvas.width,
                          height: rect.height / canvas.height)
        }

        var area: CGFloat = 0
        for (index, rect) in normalized.enumerated() {
            XCTAssertGreaterThanOrEqual(rect.minX, -tolerance, file: file, line: line)
            XCTAssertGreaterThanOrEqual(rect.minY, -tolerance, file: file, line: line)
            XCTAssertLessThanOrEqual(rect.maxX, 1 + tolerance, file: file, line: line)
            XCTAssertLessThanOrEqual(rect.maxY, 1 + tolerance, file: file, line: line)
            if minimumSize {
                XCTAssertGreaterThanOrEqual(rect.width + tolerance, 1.0 / 12, file: file, line: line)
                XCTAssertGreaterThanOrEqual(rect.height + tolerance, 1.0 / 12, file: file, line: line)
            }
            area += rect.width * rect.height
            for other in normalized.dropFirst(index + 1) {
                let overlapWidth = min(rect.maxX, other.maxX) - max(rect.minX, other.minX)
                let overlapHeight = min(rect.maxY, other.maxY) - max(rect.minY, other.minY)
                XCTAssertTrue(overlapWidth <= tolerance || overlapHeight <= tolerance, file: file, line: line)
            }
        }
        XCTAssertEqual(area, 1, accuracy: tolerance, file: file, line: line)
        if let root = layout.root {
            assertCanonical(root, permitsSameAxis: permitsSameAxis, file: file, line: line)
        }
    }

    private func assertCanonical(
        _ node: LayoutNode, parentAxis: SplitAxis? = nil, permitsSameAxis: Bool,
        file: StaticString, line: UInt
    ) {
        if case let .group(axis, children) = node {
            XCTAssertGreaterThanOrEqual(children.count, 2, file: file, line: line)
            if !permitsSameAxis {
                XCTAssertNotEqual(axis, parentAxis, file: file, line: line)
            }
            for child in children {
                assertCanonical(child, parentAxis: axis, permitsSameAxis: permitsSameAxis, file: file, line: line)
            }
        }
    }
}

// Independent reference fixture for Domain layout and history tests.
extension WidgetColor {
    static let referenceColors = [
        WidgetColor(id: "skyBlue", red: 0x00, green: 0xCF, blue: 0xFF),
        WidgetColor(id: "hotPink", red: 0xFF, green: 0x5C, blue: 0x93),
        WidgetColor(id: "brightYellow", red: 0xFF, green: 0xEB, blue: 0x3B),
        WidgetColor(id: "limeGreen", red: 0xAE, green: 0xEA, blue: 0x00),
        WidgetColor(id: "vibrantOrange", red: 0xFF, green: 0x6D, blue: 0x00)
    ]

    static var skyBlue: WidgetColor { referenceColors[0] }
    static var hotPink: WidgetColor { referenceColors[1] }
    static var brightYellow: WidgetColor { referenceColors[2] }
    static var limeGreen: WidgetColor { referenceColors[3] }
    static var vibrantOrange: WidgetColor { referenceColors[4] }
}
