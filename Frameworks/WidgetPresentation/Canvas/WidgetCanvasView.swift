import SwiftUI
import WidgetConfiguration

public struct WidgetCanvasView: View {
    @State private var model: CanvasViewModel
    @State private var capture = NativeDragCapture()
    @State private var requestedPage = 0
    @GestureState private var nativeToken: UUID? = nil

    private let coordinateSpace = "widgetLayout"
    private let strings = AppStrings()

    public init(configuration: PaletteConfiguration) {
        _model = State(initialValue: CanvasViewModel(configuration: configuration))
    }

    public var body: some View {
        GeometryReader { geometry in
            let metrics = CanvasMetrics(size: geometry.size, entryCount: model.configuration.entries.count,
                                        requestedPage: requestedPage)
            let presentation = model.presentation(in: metrics)

            ZStack {
                if presentation.mode.isEditing {
                    let generation = presentation.mode.generation
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { model.dismiss(generation: generation) }
                        .accessibilityHidden(true)
                        .id(generation)
                }

                if !metrics.slots.isEmpty {
                    WidgetPalette(metrics: metrics, configuration: model.configuration,
                                  activePaletteID: presentation.activePaletteID, strings: strings,
                                  dragGesture: dragGesture(in: metrics),
                                  selectPage: { page in
                                      guard model.session == nil else { return }
                                      requestedPage = page
                                  },
                                  activate: { index in
                                      model.activate(entryAt: index, in: capture.metrics ?? metrics)
                                  })
                    .position(x: metrics.palette.midX, y: metrics.palette.midY)
                    .transaction { transaction in
                        // Page controls and slots must switch geometry together.
                        transaction.animation = nil
                        transaction.disablesAnimations = true
                    }
                }

                WidgetCanvas(metrics: metrics, presentation: presentation,
                             configuration: model.configuration, strings: strings,
                             hold: { model.hold(id: $0, generation: $1) },
                             dismiss: { model.dismiss(generation: $0) },
                             delete: { model.delete(id: $0, generation: $1) })
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .coordinateSpace(name: coordinateSpace)
            .onChange(of: metrics, initial: true) { _, current in
                capture.metrics = current
                requestedPage = current.page
            }
            .onChange(of: nativeToken) { previous, current in
                guard let previous, previous != current else { return }
                // Native onEnded can arrive with GestureState already reset.
                Task { @MainActor in
                    await Task.yield()
                    model.cancel(token: previous)
                    if capture.token == previous {
                        capture.token = nil
                    }
                }
            }
        }
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
    }

    private func dragGesture(in metrics: CanvasMetrics) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(coordinateSpace))
            .updating($nativeToken) { _, state, _ in
                if state == nil {
                    let token = UUID()
                    capture.token = token
                    capture.started = false
                    state = token
                }
            }
            .onChanged { value in
                guard let token = capture.token else { return }
                if !capture.started {
                    capture.started = true
                    if let previous = model.session, previous.token != token {
                        model.cancel(token: previous.token)
                    }
                    model.begin(token: token, at: value.startLocation, location: value.location,
                                in: capture.metrics ?? metrics)
                } else {
                    model.move(token: token, to: value.location)
                }
            }
            .onEnded { value in
                guard let token = capture.token else { return }
                model.end(token: token, at: value.location, in: capture.metrics ?? metrics)
                capture.token = nil
            }
    }
}

private final class NativeDragCapture {
    var token: UUID?
    var started = false
    var metrics: CanvasMetrics?
}
