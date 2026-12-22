import WidgetDomain
import WidgetConfiguration

// Tests name the reference colors through the single palette definition.
extension WidgetColor {
    private static var referenceColors: [WidgetColor] {
        PaletteConfiguration.standard.entries.map(\.color)
    }

    static var skyBlue: WidgetColor { referenceColors[0] }
    static var hotPink: WidgetColor { referenceColors[1] }
    static var brightYellow: WidgetColor { referenceColors[2] }
    static var limeGreen: WidgetColor { referenceColors[3] }
    static var vibrantOrange: WidgetColor { referenceColors[4] }
}
