import SwiftUI
import WidgetDomain
import WidgetConfiguration
import WidgetPresentation

@main
struct WidgetLayoutApp: App {
    var body: some Scene {
        WindowGroup {
            WidgetCanvasView(configuration: Self.palette)
        }
    }

    private static var palette: PaletteConfiguration {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-test-extended-palette") {
            let extra = (1...24).map { index in
                PaletteEntry(color: WidgetColor(id: "custom-\(index)", red: UInt8(index * 10), green: 120, blue: 170),
                             nameKey: "palette.custom.\(index)", fallbackName: "Custom \(index)")
            }
            return PaletteConfiguration(entries: PaletteConfiguration.standard.entries + extra)
        }
        #endif
        return .standard
    }
}
