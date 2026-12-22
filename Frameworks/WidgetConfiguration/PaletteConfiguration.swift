import WidgetDomain

public struct PaletteEntry: Identifiable, Equatable {
    public let color: WidgetColor
    public let nameKey: String
    public let fallbackName: String

    public var id: String { color.id }

    public init(color: WidgetColor, nameKey: String, fallbackName: String) {
        self.color = color
        self.nameKey = nameKey
        self.fallbackName = fallbackName
    }
}

public struct PaletteConfiguration {
    public let entries: [PaletteEntry]

    public init(entries: [PaletteEntry]) {
        var seenIDs = Set<String>()
        self.entries = entries.filter { seenIDs.insert($0.id).inserted }
    }

    public static let standard = PaletteConfiguration(entries: [
        PaletteEntry(color: WidgetColor(id: "skyBlue", red: 0x00, green: 0xCF, blue: 0xFF),
                     nameKey: "palette.skyBlue", fallbackName: "Sky Blue"),
        PaletteEntry(color: WidgetColor(id: "hotPink", red: 0xFF, green: 0x5C, blue: 0x93),
                     nameKey: "palette.hotPink", fallbackName: "Hot Pink"),
        PaletteEntry(color: WidgetColor(id: "brightYellow", red: 0xFF, green: 0xEB, blue: 0x3B),
                     nameKey: "palette.brightYellow", fallbackName: "Bright Yellow"),
        PaletteEntry(color: WidgetColor(id: "limeGreen", red: 0xAE, green: 0xEA, blue: 0x00),
                     nameKey: "palette.limeGreen", fallbackName: "Lime Green"),
        PaletteEntry(color: WidgetColor(id: "vibrantOrange", red: 0xFF, green: 0x6D, blue: 0x00),
                     nameKey: "palette.vibrantOrange", fallbackName: "Vibrant Orange")
    ])
}
