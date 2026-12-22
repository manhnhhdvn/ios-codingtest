import SwiftUI
import WidgetDomain

private let placementAnimation = Animation.easeInOut(duration: 0.2)

struct WidgetTileView: View {
    let item: WidgetRenderItem
    let label: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        WidgetTileShape(color: item.widget.color, size: item.rect.size,
                        cornerRadius: item.cornerRadius, reduceMotion: reduceMotion)
            .equatable()
            .shadow(color: item.isActive ? .black.opacity(0.5) : .clear, radius: 10, x: 0, y: 2)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(label))
            .accessibilityIdentifier("widget-\(item.id.uuidString)")
            .accessibilityHidden(item.isActive)
            .position(x: item.rect.midX, y: item.rect.midY)
            .allowsHitTesting(false)
            .animation(reduceMotion ? nil : placementAnimation, value: item.motionTarget)
            .transition(.identity)
            .zIndex(item.isActive ? 1 : 0)
    }
}

private struct WidgetTileShape: View, Equatable {
    let color: WidgetColor
    let size: CGSize
    let cornerRadius: CGFloat
    let reduceMotion: Bool

    var body: some View {
        // Keep size and corner animation independent of the moving pointer.
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(color.fill)
            .frame(width: size.width, height: size.height)
            .transaction { transaction in
                transaction.animation = reduceMotion ? nil : placementAnimation
            }
    }
}

extension WidgetColor {
    var fill: Color {
        Color(red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255)
    }
}
