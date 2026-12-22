import Foundation
import XCTest
import WidgetDomain
import WidgetConfiguration
@testable import WidgetPresentation

final class LocalizationTests: XCTestCase {
    func testBundledEnglishVietnameseAndJapaneseStringsAndCustomFallback() throws {
        let english = try localizedStrings("en")
        let vietnamese = try localizedStrings("vi")
        let japanese = try localizedStrings("ja")
        let selected = AppStrings()
        XCTAssertEqual(selected.bundle.bundleURL, AppStrings.resourceBundle.bundleURL)
        XCTAssertEqual(Bundle.main.bundleIdentifier, "com.manhnguyen.WidgetLayout")
        // XCTest can load the framework from the build products instead of the embedded copy.
        for bundle in [selected.bundle, try embeddedPresentationBundle()] {
            XCTAssertNotEqual(bundle.bundleURL, Bundle.main.bundleURL)
            XCTAssertEqual(bundle.bundleIdentifier, "com.manhnguyen.WidgetPresentation")
            XCTAssertEqual(bundle.object(forInfoDictionaryKey: "CFBundlePackageType") as? String, "FMWK")
            let executableURL = try XCTUnwrap(bundle.executableURL)
            XCTAssertEqual(executableURL.lastPathComponent, "WidgetPresentation")
            XCTAssertTrue(FileManager.default.fileExists(atPath: executableURL.path))
            XCTAssertEqual(Set(bundle.localizations), Set(["en", "vi", "ja"]))
            XCTAssertEqual(bundle.developmentLocalization, "en")
        }
        let selectedLanguage = try XCTUnwrap(selected.bundle.preferredLocalizations.first)
        let expectedSelected = try localizedStrings(selectedLanguage)
        let keys = [
            "greeting.title", "greeting.full", "greeting.compact", "greeting.emptyPalette",
            "greeting.paletteUnavailable", "canvas.label", "palette.label", "palette.hint",
            "palette.previous", "palette.next", "widget.label",
            "widget.showDeleteControls", "widget.hideDeleteControls", "widget.delete"
        ]
        for key in keys {
            XCTAssertNotEqual(english.text(key), key)
            XCTAssertNotEqual(vietnamese.text(key), key)
            XCTAssertNotEqual(japanese.text(key), key)
            XCTAssertNotEqual(english.text(key), vietnamese.text(key))
            XCTAssertNotEqual(english.text(key), japanese.text(key))
            XCTAssertEqual(selected.text(key), expectedSelected.text(key))
        }

        let entries = PaletteConfiguration.standard.entries
        XCTAssertEqual(entries.map { english.name(for: $0) },
                       ["Sky Blue", "Hot Pink", "Bright Yellow", "Lime Green", "Vibrant Orange"])
        XCTAssertEqual(entries.map { vietnamese.name(for: $0) },
                       ["Xanh da trời", "Hồng đậm", "Vàng tươi", "Xanh chanh", "Cam tươi"])
        XCTAssertEqual(entries.map { japanese.name(for: $0) },
                       ["空色", "鮮やかなピンク", "鮮やかな黄色", "黄緑色", "鮮やかなオレンジ"])
        XCTAssertEqual(english.widgetLabel(for: entries[0]), "Sky Blue widget")
        XCTAssertEqual(vietnamese.widgetLabel(for: entries[0]), "Tiện ích Xanh da trời")
        XCTAssertEqual(japanese.widgetLabel(for: entries[0]), "空色のウィジェット")
        XCTAssertEqual(english.deleteLabel(for: english.widgetLabel(for: entries[0])), "Delete Sky Blue widget")
        XCTAssertEqual(vietnamese.deleteLabel(for: vietnamese.widgetLabel(for: entries[0])), "Xóa Tiện ích Xanh da trời")
        XCTAssertEqual(japanese.deleteLabel(for: japanese.widgetLabel(for: entries[0])), "空色のウィジェットを削除")
        XCTAssertEqual(japanese.text("greeting.title"), "こんにちは！")
        XCTAssertEqual(japanese.text("canvas.label"), "ウィジェットのキャンバス")
        XCTAssertEqual(japanese.text("palette.label"), "ウィジェット用の色パレット")

        let custom = PaletteEntry(color: WidgetColor(id: "custom", red: 12, green: 45, blue: 67),
                                  nameKey: "palette.custom.missing", fallbackName: "Custom")
        XCTAssertEqual(english.name(for: custom), "Custom")
        XCTAssertEqual(english.widgetLabel(for: custom), "Custom widget")
        XCTAssertEqual(selected.widgetLabel(for: custom), expectedSelected.widgetLabel(for: custom))
        XCTAssertEqual(vietnamese.name(for: custom), "Custom")
        XCTAssertEqual(vietnamese.widgetLabel(for: custom), "Tiện ích Custom")
        XCTAssertEqual(japanese.name(for: custom), "Custom")
        XCTAssertEqual(japanese.widgetLabel(for: custom), "Customのウィジェット")
    }

    func testBundledLocalizationKeyParityAndWidgetFormat() throws {
        let generalKeys = [
            "greeting.title", "greeting.full", "greeting.compact", "greeting.emptyPalette",
            "greeting.paletteUnavailable", "canvas.label", "palette.label", "palette.hint",
            "palette.previous", "palette.next", "widget.label",
            "widget.showDeleteControls", "widget.hideDeleteControls", "widget.delete"
        ]
        let expectedKeys = Set(generalKeys + PaletteConfiguration.standard.entries.map(\.nameKey))
        XCTAssertEqual(expectedKeys.count, 19)
        let embeddedBundle = try embeddedPresentationBundle()

        for language in ["en", "vi", "ja"] {
            let strings = try localizedStrings(language)
            let url = try XCTUnwrap(strings.bundle.url(forResource: "Localizable", withExtension: "strings"))
            let dictionary = try XCTUnwrap(
                PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: String]
            )
            let embeddedURL = embeddedBundle.bundleURL
                .appendingPathComponent("\(language).lproj/Localizable.strings")
            let embeddedDictionary = try XCTUnwrap(
                PropertyListSerialization.propertyList(from: Data(contentsOf: embeddedURL), format: nil) as? [String: String]
            )
            XCTAssertEqual(dictionary, embeddedDictionary, language)
            XCTAssertEqual(Set(dictionary.keys), expectedKeys, language)
            for (key, value) in dictionary {
                XCTAssertFalse(value.isEmpty, "\(language): \(key)")
                XCTAssertNotEqual(value, key, language)
            }
            for key in ["widget.label", "widget.delete"] {
                let format = try XCTUnwrap(dictionary[key])
                XCTAssertEqual(format.components(separatedBy: "%@").count, 2, language)
                XCTAssertFalse(format.replacingOccurrences(of: "%@", with: "").contains("%"), language)
            }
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
            XCTAssertEqual(strings.deleteLabel(for: strings.widgetLabel(for: entry)), "Delete \(partial.color) widget")
            XCTAssertEqual(strings.text("widget.showDeleteControls"), english.text("widget.showDeleteControls"))
            XCTAssertEqual(strings.text("widget.hideDeleteControls"), english.text("widget.hideDeleteControls"))
            XCTAssertEqual(strings.name(for: PaletteConfiguration.standard.entries[1]), "Hot Pink")
        }
    }

    private func localizedStrings(_ language: String) throws -> AppStrings {
        let path = try XCTUnwrap(AppStrings.resourceBundle.path(forResource: language, ofType: "lproj"))
        return AppStrings(bundle: try XCTUnwrap(Bundle(path: path)))
    }

    private func embeddedPresentationBundle() throws -> Bundle {
        let frameworksURL = try XCTUnwrap(Bundle.main.privateFrameworksURL)
        let embeddedBundleURL = frameworksURL.appendingPathComponent("WidgetPresentation.framework")
        let bundle = try XCTUnwrap(Bundle(url: embeddedBundleURL))
        XCTAssertEqual(bundle.bundleURL.standardizedFileURL.resolvingSymlinksInPath(),
                       embeddedBundleURL.standardizedFileURL.resolvingSymlinksInPath())
        return bundle
    }
}
