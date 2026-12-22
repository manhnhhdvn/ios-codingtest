import XCTest

final class WidgetCanvasUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
    }

    func testReferenceSequenceAndOutsideRelease() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let canvas = app.otherElements["widget-canvas"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        let bounds = canvas.frame
        XCTAssertEqual(bounds.width, bounds.height, accuracy: 2)
        XCTAssertTrue(app.staticTexts["Hi!"].exists)
        assertPalette(in: app)

        drag("skyBlue", in: app, to: canvas, x: 0.5, y: 0.5)
        let firstBlue = tiles(in: app, named: "Sky Blue").firstMatch
        XCTAssertTrue(firstBlue.waitForExistence(timeout: 3))
        let originalID = firstBlue.identifier
        assertFrame(firstBlue, in: bounds, x: 0, y: 0, width: 1, height: 1)

        // The drag crosses the canvas but ends outside. The committed state must survive.
        let outside = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08))
        app.buttons["palette-hotPink"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: outside)
        XCTAssertEqual(tiles(in: app, named: "Hot Pink").count, 0)
        assertFrame(firstBlue, in: bounds, x: 0, y: 0, width: 1, height: 1)

        drag("hotPink", in: app, to: canvas, x: 0.95, y: 0.5)
        drag("brightYellow", in: app, to: canvas, x: 0.75, y: 0.9)
        drag("limeGreen", in: app, to: canvas, x: 0.75, y: 0.51)
        drag("vibrantOrange", in: app, to: canvas, x: 0.53, y: 0.5)
        drag("skyBlue", in: app, to: canvas, x: 0.77, y: 0.5)

        let blues = tiles(in: app, named: "Sky Blue")
        XCTAssertEqual(blues.count, 2)
        let original = app.descendants(matching: .any)[originalID]
        XCTAssertTrue(original.exists)
        assertFrame(original, in: bounds, x: 0, y: 0, width: 0.5, height: 1)

        let second = blues.matching(NSPredicate(format: "identifier != %@", originalID)).firstMatch
        assertFrame(second, in: bounds, x: 2.0 / 3, y: 1.0 / 3, width: 1.0 / 6, height: 1.0 / 3)
        assertFrame(tiles(in: app, named: "Hot Pink").firstMatch, in: bounds,
                    x: 0.5, y: 0, width: 0.5, height: 1.0 / 3)
        assertFrame(tiles(in: app, named: "Bright Yellow").firstMatch, in: bounds,
                    x: 0.5, y: 2.0 / 3, width: 0.5, height: 1.0 / 3)
        assertFrame(tiles(in: app, named: "Vibrant Orange").firstMatch, in: bounds,
                    x: 0.5, y: 1.0 / 3, width: 1.0 / 6, height: 1.0 / 3)
        assertFrame(tiles(in: app, named: "Lime Green").firstMatch, in: bounds,
                    x: 5.0 / 6, y: 1.0 / 3, width: 1.0 / 6, height: 1.0 / 3)
        assertPalette(in: app)

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Six widget layout"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testLandscapeKeepsPaletteAndCanvasUsable() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let canvas = app.otherElements["widget-canvas"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        drag("skyBlue", in: app, to: canvas, x: 0.5, y: 0.5)
        let tile = tiles(in: app, named: "Sky Blue").firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 3))
        let identity = tile.identifier

        XCUIDevice.shared.orientation = .landscapeLeft
        let rotated = NSPredicate { _, _ in app.frame.width > app.frame.height }
        expectation(for: rotated, evaluatedWith: nil)
        waitForExpectations(timeout: 5)
        let bounds = canvas.frame
        XCTAssertGreaterThan(bounds.width, 0)
        XCTAssertEqual(bounds.width, bounds.height, accuracy: 2)
        XCTAssertEqual(tile.identifier, identity)
        assertFrame(tile, in: bounds, x: 0, y: 0, width: 1, height: 1)
        assertPalette(in: app)

        drag("hotPink", in: app, to: canvas, x: 0.95, y: 0.5)
        assertFrame(tile, in: bounds, x: 0, y: 0, width: 0.5, height: 1)
        assertFrame(tiles(in: app, named: "Hot Pink").firstMatch, in: bounds,
                    x: 0.5, y: 0, width: 0.5, height: 1)

        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Landscape layout"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testRapidReleaseAndEmptyPreviewRollback() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let canvas = app.otherElements["widget-canvas"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        let bounds = canvas.frame
        let blue = app.buttons["palette-skyBlue"]
        let blueSource = blue.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let outside = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08))
        blueSource.press(forDuration: 0.05, thenDragTo: outside)
        XCTAssertTrue(app.staticTexts["Hi!"].exists)
        XCTAssertEqual(tiles(in: app, named: "Sky Blue").count, 0)

        let bottom = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98))
        blueSource.press(forDuration: 0.01, thenDragTo: bottom, withVelocity: .fast, thenHoldForDuration: 0)
        let first = tiles(in: app, named: "Sky Blue").firstMatch
        assertFrame(first, in: bounds, x: 0, y: 0, width: 1, height: 1)
        let identity = first.identifier

        let pinkSource = app.buttons["palette-hotPink"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let right = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.96))
        pinkSource.press(forDuration: 0.01, thenDragTo: right, withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertEqual(tiles(in: app, named: "Sky Blue").count, 1)
        XCTAssertEqual(tiles(in: app, named: "Hot Pink").count, 1)
        XCTAssertEqual(first.identifier, identity)
        assertFrame(first, in: bounds, x: 0, y: 0, width: 0.5, height: 1)
        assertFrame(tiles(in: app, named: "Hot Pink").firstMatch, in: bounds,
                    x: 0.5, y: 0, width: 0.5, height: 1)
    }

    func testExtendedPalettePagesAndVietnameseLocalization() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN", "--ui-test-extended-palette"]
        app.launch()
        let canvas = app.otherElements["widget-canvas"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        XCTAssertEqual(canvas.label, "Khung tiện ích")
        XCTAssertTrue(app.staticTexts["Xin chào!"].exists)
        XCTAssertEqual(app.buttons["palette-skyBlue"].label, "Xanh da trời")

        let next = app.buttons["palettePage-next"]
        let previous = app.buttons["palettePage-previous"]
        let last = app.buttons["palette-custom-24"]
        XCTAssertEqual(next.label, "Các màu tiếp theo")
        XCTAssertFalse(previous.isEnabled)
        for _ in 0..<12 {
            if last.exists { break }
            XCTAssertTrue(next.isEnabled)
            next.tap()
        }

        XCTAssertTrue(last.exists)
        XCTAssertEqual(last.label, "Custom 24")
        XCTAssertEqual(last.frame.width, 50, accuracy: 2)
        XCTAssertEqual(last.frame.height, 50, accuracy: 2)
        XCTAssertFalse(next.isEnabled)
        XCTAssertTrue(previous.isEnabled)
        let bounds = canvas.frame

        drag("custom-24", in: app, to: canvas, x: 0.5, y: 0.5)
        let tile = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", "widget-", "Tiện ích Custom 24")
        ).firstMatch
        assertFrame(tile, in: bounds, x: 0, y: 0, width: 1, height: 1)
        previous.tap()
        XCTAssertFalse(last.exists)
        XCTAssertTrue(tile.exists)

        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Vietnamese custom widget and paged palette"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testJapaneseLocalizationAndNativeDrag() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        app.launch()

        let canvas = app.otherElements["widget-canvas"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        XCTAssertEqual(canvas.label, "ウィジェットのキャンバス")
        XCTAssertTrue(app.staticTexts["こんにちは！"].exists)
        XCTAssertTrue(app.staticTexts["色をキャンバスにドラッグして、自由に配置しましょう。"].exists
                      || app.staticTexts["色をここにドラッグしてください。"].exists)
        XCTAssertTrue(app.otherElements["ウィジェット用の色パレット"].exists)

        let names = [
            ("skyBlue", "空色"),
            ("hotPink", "鮮やかなピンク"),
            ("brightYellow", "鮮やかな黄色"),
            ("limeGreen", "黄緑色"),
            ("vibrantOrange", "鮮やかなオレンジ")
        ]
        for (id, name) in names {
            XCTAssertEqual(app.buttons["palette-\(id)"].label, name)
        }
        assertPalette(in: app)

        let initial = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        initial.name = "Japanese greeting and palette"
        initial.lifetime = .keepAlways
        add(initial)

        let bounds = canvas.frame
        drag("skyBlue", in: app, to: canvas, x: 0.5, y: 0.5)
        let tile = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", "widget-", "空色のウィジェット")
        ).firstMatch
        assertFrame(tile, in: bounds, x: 0, y: 0, width: 1, height: 1)
        XCTAssertFalse(app.staticTexts["こんにちは！"].exists)

        let placed = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        placed.name = "Japanese placed widget"
        placed.lifetime = .keepAlways
        add(placed)
    }

    func testDeleteRepeatedColorAndNestedReflowThenDismissAndDrag() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let canvas = app.otherElements["widget-canvas"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        let bounds = canvas.frame

        drag("skyBlue", in: app, to: canvas, x: 0.5, y: 0.5)
        let original = tiles(in: app, named: "Sky Blue").firstMatch.identifier
        drag("hotPink", in: app, to: canvas, x: 0.95, y: 0.5)
        drag("brightYellow", in: app, to: canvas, x: 0.75, y: 0.9)
        drag("limeGreen", in: app, to: canvas, x: 0.75, y: 0.51)
        drag("vibrantOrange", in: app, to: canvas, x: 0.53, y: 0.5)
        drag("skyBlue", in: app, to: canvas, x: 0.77, y: 0.5)

        let second = tiles(in: app, named: "Sky Blue")
            .matching(NSPredicate(format: "identifier != %@", original)).firstMatch.identifier
        let orange = tiles(in: app, named: "Vibrant Orange").firstMatch.identifier
        let green = tiles(in: app, named: "Lime Green").firstMatch
        holdTile(app.descendants(matching: .any)[second])
        assertDeleteControls(in: app, count: 6)
        attachScreenshot("Delete controls on the six-widget layout")

        deleteButton(second, in: app).tap()
        XCTAssertFalse(app.descendants(matching: .any)[second].exists)
        XCTAssertTrue(app.descendants(matching: .any)[original].exists)
        assertDeleteControls(in: app, count: 5)
        assertFrame(green, in: bounds, x: 0.75, y: 1.0 / 3, width: 0.25, height: 1.0 / 3)
        deleteButton(orange, in: app).tap()
        assertDeleteControls(in: app, count: 4)
        assertFrame(green, in: bounds, x: 0.5, y: 1.0 / 3, width: 0.5, height: 1.0 / 3)
        attachScreenshot("Nested removal and collapsed group")

        green.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.8)).tap()
        XCTAssertEqual(deleteControls(in: app).count, 0)
        holdTile(green)
        assertDeleteControls(in: app, count: 4)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        XCTAssertEqual(deleteControls(in: app).count, 0)

        holdTile(green)
        assertDeleteControls(in: app, count: 4)
        let outside = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08))
        app.buttons["palette-hotPink"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: outside)
        XCTAssertEqual(deleteControls(in: app).count, 0)
        XCTAssertEqual(allTiles(in: app).count, 4)
        holdTile(green)
        drag("skyBlue", in: app, to: canvas, x: 0.75, y: 0.5)
        XCTAssertEqual(deleteControls(in: app).count, 0)
        XCTAssertEqual(allTiles(in: app).count, 5)
    }

    func testDenseDeleteTargetsStayContainedThroughRotation() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let canvas = app.otherElements["widget-canvas"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        drag("skyBlue", in: app, to: canvas, x: 0.5, y: 0.5)
        for _ in 1..<12 {
            drag("skyBlue", in: app, to: canvas, x: 0.999, y: 0.5)
        }
        let sorted = allTiles(in: app).allElementsBoundByIndex.sorted { $0.frame.minX < $1.frame.minX }
        XCTAssertEqual(sorted.count, 12)
        let victim = sorted[5].identifier
        let neighbors = Set(sorted.map(\.identifier)).subtracting([victim])
        holdTile(sorted[5])
        assertDeleteControls(in: app, count: 12)
        holdTile(sorted[6])
        assertDeleteControls(in: app, count: 12)
        attachScreenshot("Dense portrait delete controls")

        XCUIDevice.shared.orientation = .landscapeLeft
        let rotated = NSPredicate { _, _ in app.frame.width > app.frame.height }
        expectation(for: rotated, evaluatedWith: nil)
        waitForExpectations(timeout: 5)
        assertDeleteControls(in: app, count: 12)
        attachScreenshot("Dense landscape delete controls")
        deleteButton(victim, in: app).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertFalse(app.descendants(matching: .any)[victim].exists)
        XCTAssertEqual(Set(allTiles(in: app).allElementsBoundByIndex.map(\.identifier)), neighbors)
        assertDeleteControls(in: app, count: 11)
        let bounds = canvas.frame
        let survivors = allTiles(in: app).allElementsBoundByIndex.sorted { $0.frame.minX < $1.frame.minX }
        for (index, tile) in survivors.enumerated() {
            assertFrame(tile, in: bounds, x: CGFloat(index) / 11, y: 0, width: 1.0 / 11, height: 1)
        }
        attachScreenshot("Dense landscape after deleting only the selected tile")

        // Split one narrow column vertically until the smallest tile is almost square.
        for _ in 1..<12 {
            drag("hotPink", in: app, to: canvas, x: 0.5 / 11, y: 0.999)
        }
        XCTAssertEqual(allTiles(in: app).count, 22)
        XCTAssertEqual(deleteControls(in: app).count, 0)
        guard let tiny = tiles(in: app, named: "Hot Pink").allElementsBoundByIndex
            .max(by: { $0.frame.minY < $1.frame.minY }) else {
            return XCTFail("Missing minimum-height widget")
        }
        let tinyID = tiny.identifier
        holdTile(tiny)
        XCTAssertTrue(tiny.exists)
        assertDeleteControls(in: app, count: 22)
        attachScreenshot("Tiny committed tile survives long press when its X appears")
        let remainingIDs = Set(allTiles(in: app).allElementsBoundByIndex.map(\.identifier)).subtracting([tinyID])
        deleteButton(tinyID, in: app).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertEqual(Set(allTiles(in: app).allElementsBoundByIndex.map(\.identifier)), remainingIDs)
        assertDeleteControls(in: app, count: 21)
    }

    func testJapaneseDeleteLabelAndLastRemovalAfterRapidPlacement() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        app.launch()
        let canvas = app.otherElements["widget-canvas"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        let blue = app.buttons["palette-skyBlue"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let bottom = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98))
        blue.press(forDuration: 0.01, thenDragTo: bottom, withVelocity: .fast, thenHoldForDuration: 0)
        let tile = allTiles(in: app).firstMatch
        let id = tile.identifier
        holdTile(tile)
        assertDeleteControls(in: app, count: 1)
        let button = deleteButton(id, in: app)
        XCTAssertEqual(button.label, "空色のウィジェットを削除")
        attachScreenshot("Japanese delete control")
        button.tap()
        XCTAssertEqual(allTiles(in: app).count, 0)
        XCTAssertEqual(deleteControls(in: app).count, 0)
        XCTAssertTrue(app.staticTexts["こんにちは！"].exists)
    }

    private func allTiles(in app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "widget-"))
            .matching(NSPredicate(format: "identifier != %@", "widget-canvas"))
    }

    private func deleteControls(in app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "delete-widget-"))
    }

    private func deleteButton(_ tileID: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons["delete-\(tileID)"]
    }

    private func holdTile(_ tile: XCUIElement) {
        tile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.65)
    }

    private func assertDeleteControls(in app: XCUIApplication, count: Int,
                                      file: StaticString = #filePath, line: UInt = #line) {
        let tiles = allTiles(in: app).allElementsBoundByIndex
        XCTAssertEqual(tiles.count, count, file: file, line: line)
        XCTAssertEqual(deleteControls(in: app).count, count, file: file, line: line)
        var frames: [CGRect] = []
        for tile in tiles {
            let button = deleteButton(tile.identifier, in: app)
            XCTAssertTrue(button.exists, file: file, line: line)
            let frame = button.frame
            let bounds = tile.frame
            let side = min(44, bounds.width, bounds.height)
            XCTAssertEqual(frame.width, side, accuracy: 2, file: file, line: line)
            XCTAssertEqual(frame.height, side, accuracy: 2, file: file, line: line)
            XCTAssertEqual(frame.maxX, bounds.maxX, accuracy: 2, file: file, line: line)
            XCTAssertEqual(frame.minY, bounds.minY, accuracy: 2, file: file, line: line)
            for previous in frames {
                let overlap = frame.intersection(previous)
                XCTAssertTrue(overlap.isNull || overlap.width <= 1 || overlap.height <= 1,
                              file: file, line: line)
            }
            frames.append(frame)
        }
    }

    private func attachScreenshot(_ name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private func drag(_ color: String, in app: XCUIApplication, to canvas: XCUIElement,
                      x: CGFloat, y: CGFloat) {
        let source = app.buttons["palette-\(color)"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let destination = canvas.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
        source.press(forDuration: 0.05, thenDragTo: destination)
    }

    private func tiles(in app: XCUIApplication, named color: String) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", "widget-", "\(color) widget")
        )
    }

    private func assertPalette(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let names = ["skyBlue", "hotPink", "brightYellow", "limeGreen", "vibrantOrange"]
        var previousMaxX: CGFloat = 0
        for name in names {
            let button = app.buttons["palette-\(name)"]
            XCTAssertTrue(button.exists, file: file, line: line)
            XCTAssertEqual(button.frame.width, 50, accuracy: 2, file: file, line: line)
            XCTAssertEqual(button.frame.height, 50, accuracy: 2, file: file, line: line)
            XCTAssertGreaterThanOrEqual(button.frame.minX, previousMaxX, file: file, line: line)
            previousMaxX = button.frame.maxX
        }
    }

    private func assertFrame(
        _ element: XCUIElement, in bounds: CGRect,
        x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(element.waitForExistence(timeout: 3), file: file, line: line)
        let expected = CGRect(x: bounds.minX + bounds.width * x, y: bounds.minY + bounds.height * y,
                              width: bounds.width * width, height: bounds.height * height)
        let actual = element.frame
        XCTAssertEqual(actual.minX, expected.minX, accuracy: 2, file: file, line: line)
        XCTAssertEqual(actual.minY, expected.minY, accuracy: 2, file: file, line: line)
        XCTAssertEqual(actual.width, expected.width, accuracy: 2, file: file, line: line)
        XCTAssertEqual(actual.height, expected.height, accuracy: 2, file: file, line: line)
    }
}
