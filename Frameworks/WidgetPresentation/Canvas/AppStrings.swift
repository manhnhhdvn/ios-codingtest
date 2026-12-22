import Foundation
import WidgetConfiguration

private final class PresentationResourceToken: NSObject {}

struct AppStrings {
    static let resourceBundle = Bundle(for: PresentationResourceToken.self)

    let bundle: Bundle
    private let englishBundle: Bundle?

    init(bundle: Bundle = AppStrings.resourceBundle) {
        self.bundle = bundle
        englishBundle = Self.resourceBundle.url(forResource: "en", withExtension: "lproj").flatMap(Bundle.init(url:))
    }

    func text(_ key: String) -> String {
        let fallback = englishBundle?.localizedString(forKey: key, value: key, table: nil) ?? key
        return bundle.localizedString(forKey: key, value: fallback, table: nil)
    }

    func name(for entry: PaletteEntry) -> String {
        bundle.localizedString(forKey: entry.nameKey, value: entry.fallbackName, table: nil)
    }

    func deleteLabel(for widgetLabel: String) -> String {
        String(format: text("widget.delete"), widgetLabel)
    }

    func widgetLabel(for entry: PaletteEntry) -> String {
        String(format: text("widget.label"), name(for: entry))
    }
}
