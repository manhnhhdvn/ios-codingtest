import SwiftUI
import WidgetConfiguration

struct WidgetCanvas: View {
    let metrics: CanvasMetrics
    let presentation: CanvasPresentation
    let configuration: PaletteConfiguration
    let strings: AppStrings
    let hold: (UUID, UUID) -> Void
    let dismiss: (UUID) -> Void
    let delete: (UUID, UUID) -> Void

    var body: some View {
        ZStack {
            backdrop
                .position(x: metrics.canvas.midX, y: metrics.canvas.midY)

            // Floating, previewing and committed widgets use the same view identity.
            ForEach(presentation.items) { item in
                let entry = configuration.entries.first { $0.id == item.widget.color.id }
                let label = entry.map { strings.widgetLabel(for: $0) } ?? item.widget.color.id
                WidgetTileView(item: item, label: label, strings: strings,
                               mode: presentation.mode, canInteract: presentation.canInteractWithTiles,
                               hold: hold, dismiss: dismiss, delete: delete)
            }
        }
    }

    private var backdrop: some View {
        ZStack {
            Color.clear
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(strings.text("canvas.label")))
                .accessibilityHidden(presentation.showGreeting)
            if presentation.showGreeting {
                EmptyCanvas(strings: strings, hasColors: !configuration.entries.isEmpty,
                            paletteAvailable: !metrics.slots.isEmpty)
            }
        }
        .frame(width: metrics.canvas.width, height: metrics.canvas.height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(strings.text("canvas.label")))
        .accessibilityIdentifier("widget-canvas")
    }
}

private struct EmptyCanvas: View {
    let strings: AppStrings
    let hasColors: Bool
    let paletteAvailable: Bool

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 36)
                .strokeBorder(Color.secondary.opacity(colorScheme == .dark ? 0.75 : 0.3),
                              style: StrokeStyle(lineWidth: 2, dash: [4, 4]))
                .accessibilityHidden(true)

            ViewThatFits(in: .vertical) {
                greeting(iconSize: 56, spacing: 12, message: message(compact: false))
                    .fixedSize(horizontal: false, vertical: true)
                greeting(iconSize: 32, spacing: 8, message: message(compact: true))
                    .fixedSize(horizontal: false, vertical: true)
                ScrollView {
                    greeting(iconSize: 32, spacing: 8, message: message(compact: true))
                }
            }
            .padding(24)
        }
    }

    private func message(compact: Bool) -> String {
        if !hasColors { return strings.text("greeting.emptyPalette") }
        if !paletteAvailable { return strings.text("greeting.paletteUnavailable") }
        return strings.text(compact ? "greeting.compact" : "greeting.full")
    }

    private func greeting(iconSize: CGFloat, spacing: CGFloat, message: String) -> some View {
        VStack(spacing: spacing) {
            Image(systemName: "hand.wave")
                .font(.system(size: iconSize))
                .accessibilityHidden(true)
            Text(strings.text("greeting.title"))
                .font(.title2.weight(.semibold))
            Text(message)
                .font(.title3)
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Color(red: 128.0 / 255, green: 128.0 / 255, blue: 128.0 / 255))
    }
}
