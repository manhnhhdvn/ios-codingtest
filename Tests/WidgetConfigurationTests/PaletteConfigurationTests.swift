import XCTest
import WidgetDomain
import WidgetConfiguration

final class PaletteConfigurationTests: XCTestCase {
    func testDefaultOrderAndExactRGBValues() {
        let entries = PaletteConfiguration.standard.entries
        XCTAssertEqual(entries.map(\.id), ["skyBlue", "hotPink", "brightYellow", "limeGreen", "vibrantOrange"])
        XCTAssertEqual(entries.map { UInt32($0.color.red) << 16 | UInt32($0.color.green) << 8 | UInt32($0.color.blue) },
                       [0x00CFFF, 0xFF5C93, 0xFFEB3B, 0xAEEA00, 0xFF6D00])
        XCTAssertEqual(entries.map(\.nameKey), [
            "palette.skyBlue", "palette.hotPink", "palette.brightYellow", "palette.limeGreen", "palette.vibrantOrange"
        ])
        XCTAssertEqual(entries.map(\.fallbackName), ["Sky Blue", "Hot Pink", "Bright Yellow", "Lime Green", "Vibrant Orange"])
    }

    func testDuplicateIDsRetainFirstEntryAndDifferentIDsCanShareColor() {
        let first = PaletteEntry(color: WidgetColor(id: "a", red: 1, green: 2, blue: 3),
                                 nameKey: "a", fallbackName: "A")
        let duplicate = PaletteEntry(color: WidgetColor(id: "a", red: 9, green: 8, blue: 7),
                                     nameKey: "b", fallbackName: "B")
        let sameRGB = PaletteEntry(color: WidgetColor(id: "c", red: 1, green: 2, blue: 3),
                                   nameKey: "c", fallbackName: "C")
        XCTAssertEqual(PaletteConfiguration(entries: [first, duplicate, sameRGB]).entries, [first, sameRGB])
        XCTAssertTrue(PaletteConfiguration(entries: []).entries.isEmpty)
        XCTAssertNotEqual(first.color, sameRGB.color)
    }
}
