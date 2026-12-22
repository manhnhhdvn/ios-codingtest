import Foundation
import XCTest
import WidgetDomain
import WidgetConfiguration
@testable import WidgetPresentation

final class LocalizationTests: XCTestCase {
    func testBundledEnglishStringsAndCustomFallback() throws {
        let english = try localizedStrings("en")
        let selected = AppStrings()
        XCTAssertEqual(selected.bundle.bundleURL, AppStrings.resourceBundle.bundleURL)
        let keys = [
            "greeting.title", "greeting.full", "greeting.compact", "greeting.emptyPalette",
            "greeting.paletteUnavailable", "canvas.label", "palette.label", "palette.hint",
            "palette.previous", "palette.next", "widget.label"
        ]
        for key in keys {
            XCTAssertNotEqual(english.text(key), key)
            XCTAssertEqual(selected.text(key), english.text(key))
        }

        let entries = PaletteConfiguration.standard.entries
        XCTAssertEqual(entries.map { english.name(for: $0) },
                       ["Sky Blue", "Hot Pink", "Bright Yellow", "Lime Green", "Vibrant Orange"])
        XCTAssertEqual(english.widgetLabel(for: entries[0]), "Sky Blue widget")

        let custom = PaletteEntry(color: WidgetColor(id: "custom", red: 12, green: 45, blue: 67),
                                  nameKey: "palette.custom.missing", fallbackName: "Custom")
        XCTAssertEqual(english.name(for: custom), "Custom")
        XCTAssertEqual(english.widgetLabel(for: custom), "Custom widget")
        XCTAssertEqual(selected.widgetLabel(for: custom), "Custom widget")
    }

    func testBundledLocalizationKeyParityAndWidgetFormat() throws {
        let generalKeys = [
            "greeting.title", "greeting.full", "greeting.compact", "greeting.emptyPalette",
            "greeting.paletteUnavailable", "canvas.label", "palette.label", "palette.hint",
            "palette.previous", "palette.next", "widget.label"
        ]
        let expectedKeys = Set(generalKeys + PaletteConfiguration.standard.entries.map(\.nameKey))
        XCTAssertEqual(expectedKeys.count, 16)

        for language in ["en"] {
            let strings = try localizedStrings(language)
            let url = try XCTUnwrap(strings.bundle.url(forResource: "Localizable", withExtension: "strings"))
            let dictionary = try XCTUnwrap(
                PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: String]
            )
            XCTAssertEqual(Set(dictionary.keys), expectedKeys, language)
            for (key, value) in dictionary {
                XCTAssertFalse(value.isEmpty, "\(language): \(key)")
                XCTAssertNotEqual(value, key, language)
            }
            let format = try XCTUnwrap(dictionary["widget.label"])
            XCTAssertEqual(format.components(separatedBy: "%@").count, 2, language)
            XCTAssertFalse(format.replacingOccurrences(of: "%@", with: "").contains("%"), language)
        }
    }

    func testMissingPartialLocaleKeysFallbackToBundledEnglish() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }

        let english = try localizedStrings("en")
        let entry = PaletteConfiguration.standard.entries[0]
        let partialTranslations = [
            (language: "vi", greeting: "Xin chào thử nghiệm!", color: "Xanh da trời"),
            (language: "ja", greeting: "こんにちは、テストです！", color: "空色")
        ]

        for partial in partialTranslations {
            let locale = folder.appendingPathComponent("\(partial.language).lproj", isDirectory: true)
            try FileManager.default.createDirectory(at: locale, withIntermediateDirectories: true)
            let translations = """
            "greeting.title" = "\(partial.greeting)";
            "palette.skyBlue" = "\(partial.color)";
            """
            try translations.write(to: locale.appendingPathComponent("Localizable.strings"),
                                   atomically: true, encoding: .utf8)

            let strings = AppStrings(bundle: try XCTUnwrap(Bundle(url: locale)))
            XCTAssertEqual(strings.text("greeting.title"), partial.greeting)
            XCTAssertEqual(strings.text("greeting.full"), english.text("greeting.full"))
            XCTAssertEqual(strings.text("widget.label"), "%@ widget")
            XCTAssertEqual(strings.widgetLabel(for: entry), "\(partial.color) widget")
            XCTAssertEqual(strings.name(for: PaletteConfiguration.standard.entries[1]), "Hot Pink")
        }
    }

    private func localizedStrings(_ language: String) throws -> AppStrings {
        let path = try XCTUnwrap(AppStrings.resourceBundle.path(forResource: language, ofType: "lproj"))
        return AppStrings(bundle: try XCTUnwrap(Bundle(path: path)))
    }
}
