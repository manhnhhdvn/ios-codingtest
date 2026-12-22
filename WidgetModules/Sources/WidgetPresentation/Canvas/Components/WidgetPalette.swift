import SwiftUI
import WidgetConfiguration

struct WidgetPalette<Drag: Gesture>: View {
    let metrics: CanvasMetrics
    let configuration: PaletteConfiguration
    let activePaletteID: String?
    let strings: AppStrings
    let dragGesture: Drag
    let selectPage: (Int) -> Void
    let activate: (Int) -> Void

    var body: some View {
        ZStack {
            Capsule()
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
                .shadow(color: .black.opacity(0.14), radius: 10, x: 0, y: 3)
                .allowsHitTesting(false)

            ZStack {
                ForEach(metrics.slots) { slot in
                    let entry = configuration.entries[slot.index]
                    colorControl(entry, slot: slot)
                        .position(localCenter(of: slot.rect))
                }
            }
            .frame(width: metrics.palette.width, height: metrics.palette.height)
            .contentShape(PaletteSlotShape(rects: metrics.slots.map { localRect(of: $0.rect) }))
            .gesture(dragGesture)

            if let previous = metrics.previousButton, let next = metrics.nextButton {
                pageButton(previous: true, rect: previous)
                    .position(localCenter(of: previous))
                pageButton(previous: false, rect: next)
                    .position(localCenter(of: next))
            }
        }
        .frame(width: metrics.palette.width, height: metrics.palette.height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(strings.text("palette.label")))
    }

    private func colorControl(_ entry: PaletteEntry, slot: PaletteSlot) -> some View {
        ZStack {
            if activePaletteID == entry.id {
                Circle()
                    .strokeBorder(entry.color.fill.opacity(0.55),
                                  style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
            } else {
                Circle().fill(entry.color.fill)
            }
        }
        .frame(width: slot.rect.width, height: slot.rect.height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(strings.name(for: entry)))
        .accessibilityHint(Text(strings.text("palette.hint")))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("palette-\(entry.id)")
        .accessibilityAction { activate(slot.index) }
    }

    private func pageButton(previous: Bool, rect: CGRect) -> some View {
        let destination = metrics.page + (previous ? -1 : 1)
        let enabled = activePaletteID == nil && (0..<metrics.pageCount).contains(destination)

        return Button {
            selectPage(destination)
        } label: {
            Image(systemName: previous ? "chevron.left" : "chevron.right")
                .font(.system(size: 16, weight: .semibold))
                .frame(width: rect.width, height: rect.height)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(enabled ? Color.primary : Color.secondary)
        .disabled(!enabled)
        .accessibilityLabel(Text(strings.text(previous ? "palette.previous" : "palette.next")))
        .accessibilityIdentifier(previous ? "palettePage-previous" : "palettePage-next")
    }

    private func localRect(of rect: CGRect) -> CGRect {
        rect.offsetBy(dx: -metrics.palette.minX, dy: -metrics.palette.minY)
    }

    private func localCenter(of rect: CGRect) -> CGPoint {
        let local = localRect(of: rect)
        return CGPoint(x: local.midX, y: local.midY)
    }
}

private struct PaletteSlotShape: Shape {
    let rects: [CGRect]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRects(rects)
        return path
    }
}
