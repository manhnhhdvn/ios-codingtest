import SwiftUI
import UIKit
import WidgetDomain

private let placementAnimation = Animation.easeInOut(duration: 0.2)

struct WidgetTileView: View {
    let item: WidgetRenderItem
    let label: String
    let strings: AppStrings
    let mode: CanvasInteractionMode
    let canInteract: Bool
    let hold: (UUID, UUID) -> Void
    let dismiss: (UUID) -> Void
    let delete: (UUID, UUID) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var editing: Bool { mode.isEditing && canInteract && !item.isActive }
    private var disableMotion: Bool { reduceMotion || mode.isEditing }

    var body: some View {
        ZStack {
            WidgetTileShape(color: item.widget.color, size: item.rect.size,
                            cornerRadius: item.cornerRadius, disableMotion: disableMotion)
                .equatable()
                .shadow(color: item.isActive ? .black.opacity(0.5) : .clear, radius: 10, x: 0, y: 2)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
                .position(x: item.rect.midX, y: item.rect.midY)
                .animation(disableMotion ? nil : placementAnimation, value: item.motionTarget)

            if !item.isActive {
                ZStack(alignment: .topTrailing) {
                    interactionLayer
                        .id(mode.generation)

                    if editing {
                        deleteButton
                    }
                }
                .position(x: item.rect.midX, y: item.rect.midY)
                .animation(disableMotion ? nil : placementAnimation, value: item.motionTarget)
            }
        }
        .transaction { transaction in
            if mode.isEditing {
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
        }
        .transition(.identity)
        .zIndex(item.isActive ? 1 : 0)
    }

    private var interactionLayer: some View {
        Rectangle()
            .fill(.clear)
            .frame(width: item.rect.width, height: item.rect.height)
            .contentShape(Rectangle())
            .overlay {
                if canInteract {
                    TileInteractionSurface(
                        hold: { hold(item.id, mode.generation) },
                        tap: { dismiss(mode.generation) }
                    )
                    .accessibilityHidden(true)
                }
            }
            .allowsHitTesting(canInteract)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(label))
            .accessibilityIdentifier("widget-\(item.id.uuidString)")
            .accessibilityActions {
                if canInteract {
                    if editing {
                        Button(strings.text("widget.hideDeleteControls")) { dismiss(mode.generation) }
                        Button(strings.deleteLabel(for: label)) { delete(item.id, mode.generation) }
                    } else {
                        Button(strings.text("widget.showDeleteControls")) { hold(item.id, mode.generation) }
                    }
                }
            }
    }

    private var deleteButton: some View {
        let side = CanvasMetrics.deleteControlSide(in: item.rect.size)
        return Button {
            delete(item.id, mode.generation)
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: min(12, side * 0.36), weight: .bold))
                .foregroundStyle(Color(uiColor: .label))
                .frame(width: min(24, side), height: min(24, side))
                .background(Color(uiColor: .systemBackground), in: Circle())
                .frame(width: side, height: side)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(strings.deleteLabel(for: label)))
        .accessibilityIdentifier("delete-widget-\(item.id.uuidString)")
    }
}

// Explicit native failure precedence also works when holding an already editing tile.
private struct TileInteractionSurface: UIViewRepresentable {
    let hold: () -> Void
    let tap: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(hold: hold, tap: tap)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        let longPress = UILongPressGestureRecognizer(target: context.coordinator,
                                                     action: #selector(Coordinator.didHold(_:)))
        longPress.minimumPressDuration = 0.5
        let shortTap = UITapGestureRecognizer(target: context.coordinator,
                                              action: #selector(Coordinator.didTap(_:)))
        shortTap.require(toFail: longPress)
        view.addGestureRecognizer(longPress)
        view.addGestureRecognizer(shortTap)
        return view
    }

    // The enclosing generation key recreates the coordinator for each gesture lifetime.
    func updateUIView(_ uiView: UIView, context: Context) {}

    final class Coordinator: NSObject {
        let hold: () -> Void
        let tap: () -> Void

        init(hold: @escaping () -> Void, tap: @escaping () -> Void) {
            self.hold = hold
            self.tap = tap
        }

        @objc func didHold(_ recognizer: UILongPressGestureRecognizer) {
            if recognizer.state == .began { hold() }
        }

        @objc func didTap(_ recognizer: UITapGestureRecognizer) {
            if recognizer.state == .ended { tap() }
        }
    }
}

private struct WidgetTileShape: View, Equatable {
    let color: WidgetColor
    let size: CGSize
    let cornerRadius: CGFloat
    let disableMotion: Bool

    var body: some View {
        // Keep size and corner animation independent of the moving pointer.
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(color.fill)
            .frame(width: size.width, height: size.height)
            .transaction { transaction in
                transaction.animation = disableMotion ? nil : placementAnimation
            }
    }
}

extension WidgetColor {
    var fill: Color {
        Color(red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255)
    }
}
