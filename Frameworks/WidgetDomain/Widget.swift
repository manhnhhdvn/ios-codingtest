import Foundation

public struct WidgetColor: Identifiable, Hashable {
    public let id: String
    public let red: UInt8
    public let green: UInt8
    public let blue: UInt8

    public init(id: String, red: UInt8, green: UInt8, blue: UInt8) {
        self.id = id
        self.red = red
        self.green = green
        self.blue = blue
    }
}

public struct Widget: Identifiable, Equatable {
    public let id: UUID
    public let color: WidgetColor

    public init(id: UUID, color: WidgetColor) {
        self.id = id
        self.color = color
    }
}
