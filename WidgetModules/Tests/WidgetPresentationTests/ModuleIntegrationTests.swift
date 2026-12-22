import CoreGraphics
import Foundation
import XCTest
import WidgetDomain
import WidgetConfiguration
import WidgetPresentation

final class ModuleIntegrationTests: XCTestCase {
    @MainActor
    func testPublicModulesComposeCanvasWithCustomPaletteAndHistory() {
        let color = WidgetColor(id: "custom", red: 12, green: 34, blue: 56)
        let entry = PaletteEntry(color: color, nameKey: "palette.custom", fallbackName: "Custom")
        let configuration = PaletteConfiguration(entries: [entry])
        XCTAssertEqual(configuration.entries, [entry])

        let widget = Widget(id: UUID(), color: color)
        var history = LayoutHistory()
        XCTAssertTrue(history.current.isEmpty)
        XCTAssertTrue(history.commit(history.current.dropping(widget, at: .zero)))
        let canvas = CGRect(x: 0, y: 0, width: 100, height: 100)
        let frames = history.current.frames(in: canvas)
        XCTAssertEqual(frames.map(\.widget), [widget])
        XCTAssertEqual(frames.map(\.rect), [canvas])
        XCTAssertTrue(history.undo())
        XCTAssertTrue(history.current.isEmpty)
        XCTAssertTrue(history.redo())
        XCTAssertEqual(history.current.frames(in: canvas), frames)

        _ = WidgetCanvasView(configuration: configuration)
    }
}
