# Layout design

## Module boundaries

[WidgetLayout.xcodeproj](../WidgetLayout.xcodeproj/project.pbxproj) defines three native dynamic framework targets. `WidgetDomain` owns the immutable model, pure layout operations and in-memory history. `WidgetConfiguration` supplies ordered palette entries. `WidgetPresentation` contains canvas geometry, an observable ViewModel, SwiftUI components and localized resources. The `WidgetLayout` app composes those products via `WidgetCanvasView(configuration:)`.

A single Model-View module was initially sufficient, but combining layout, gesture state and rendering in the view made them harder to test independently. MVVM separates state management from rendering. Native framework targets enforce the dependency direction. The app links and embeds each framework once; frameworks link their dependencies without embedding them. Local SwiftPM targets had convenient automatic resource management but the native dynamic frameworks now provide explicit resource ownership and runtime boundaries. Static frameworks would require deliberate resource packaging and transitive link configuration; dynamic frameworks introduce a small startup and size cost. No external framework distribution or library evolution is required. Full Clean Architecture with repositories, use cases and a DI container would add complexity here because there are no persistence or network data sources. Concrete value types and initializer injection are sufficient.

## Layout representation

`WidgetLayout` stores an optional ordered recursive tree. Each leaf has an immutable `Widget` containing its own UUID and captured `WidgetColor`. Each group has at least two children sharing equal space along a horizontal or vertical axis. Insertion-only trees have alternating group axes. Deletion may expose adjacent groups with the same axis, preserving their distinct equal-space allocations.

A flat rectangle array does not retain nesting relationships. Repeated equal splits in a binary tree cannot represent equal thirds directly. The ordered n-ary partition tree retains relationships and supports equal redistribution when a sibling is inserted, including resizing descendants.

```text
horizontal
  blue
  vertical
    pink
    horizontal
      orange
      blue
      lime
    yellow
```

Frames, gesture state and identity generation are outside the tree. Arbitrarily overlapping layouts are outside the model's scope.

## Frame calculation

`frames(in:)` recursively divides a supplied rectangle along each group's axis. Successive child boundaries use fractions of the parent span, share edges and end exactly at the parent's maximum. The leaves produce frames in display order. The same algorithm handles the normalized unit square and an actual canvas rectangle.

Valid frames cover the entire canvas with disjoint interiors and no gaps. Empty trees, invalid or numerically unrepresentable bounds, and child subdivisions whose spans collapse or cannot be represented equally return no frames. Relative span precision is checked within `1e-9`. `WidgetGeometry.isRepresentable(_:)` shares this validation between Domain and Presentation. Rounded tile corners do not affect the partition.

## Pure drop

`dropping(_:at:)` accepts a widget with a caller-supplied UUID and a canvas-local point normalized to [0, 1] on both axes. It returns a new layout and preserves the input.

- The first valid drop fills the canvas. Nonfinite or outside coordinates and duplicate UUIDs return the original layout.
- A shared seam belongs to the following sibling, while outer maximum edges remain inclusive.
- Select the nearest edge in the leaf containing the point using fractional distances within that leaf. Ties within `1e-12` are resolved bottom, trailing, top, leading.
- Insert before or after the target in its immediate parent if the chosen axis matches; otherwise create a new two-child group at that leaf.
- Reject the whole candidate if any leaf would become smaller than 1/12 of the canvas width or height (tolerance `1e-9`), including existing descendants.

`CanvasMetrics` checks real inclusive canvas bounds before normalizing and clamps roundoff only for inside points. Presentation also rejects an otherwise valid drop whose frames are unrepresentable on the actual canvas.

## Pure removal

`removing(id:)` returns a new layout by UUID. Unknown IDs leave the value unchanged. Removing a leaf preserves the order and identity of surviving siblings and collapses a unary group into its remaining child. The last deletion produces an empty tree. Surviving extents cannot shrink because a partition has fewer siblings or retains the same enclosing rectangle. Adjacent same-axis groups revealed by collapse keep their own equal partitions. Flattening these groups would change unrelated branch weights and could violate the 1/12 minimum.

## Interaction and adaptive geometry

The centered square fits the safe-area width and height left above the palette. The same metrics drive visual placement and hit testing. The five default colors (Sky Blue, Hot Pink, Bright Yellow, Lime Green and Vibrant Orange) use 50 pt circles and adaptive spacing. Larger configurations page using 44 pt navigation buttons. An empty palette frees its reserved space, which can enlarge the canvas. Unavailable geometry hides the controls.

`CanvasViewModel` uses iOS 17 Observation to own one committed history and one transient drag session. A native drag captures the palette value and a fresh UUID. Its preview is derived from the committed layout with the pure drop. Leaving or rejecting the target restores committed frames while the active 50 pt circle follows the touch. Release recomputes the drop using the final position and current metrics. An accepted preview retains its UUID and immediately becomes committed. Matching session tokens isolate stale completions and cancellations.

The same opaque shape is retained from floating circle to preview and committed tile. Geometry changes animate over approximately 0.2 seconds, including sibling reflow and corners changing to 36 pt. The active shadow is black at 50% opacity, radius 10 and vertical offset 2 pt. The greeting remains behind the active shape until placement. Floating motion tracks the touch directly and Reduce Motion disables placement animation. The greeting supports Dynamic Type, and accessibility labels are localized. Assistive activation uses the same placement logic at the canvas center.

A long press on a committed tile enters deletion mode. X controls appear on all committed tiles. Each is a separate button contained within its tile, up to 44 pt in size with an adaptive icon. A tile body or background tap exits. A valid palette drag or assistive placement also exits, and the last deletion restores the greeting. The transparent tile hit layer uses native tap and long-press recognizers with explicit failure precedence. A separate interaction generation binds each gesture and button to its current mode, preventing stale callbacks from deleting or dismissing a later mode. Deletion reflows immediately for reliable hit geometry, while the existing drag animation remains active outside edit mode. Localized named accessibility actions also expose editing and deletion.

## History and extensions

`LayoutHistory.current` is the sole committed layout. The in-memory history keeps up to 50 previous snapshots with undo, redo and undoable reset. Each accepted placement or deletion commits once. Preview, cancellation, rejection and no-op operations preserve redo; a new accepted commit after undo clears it. Navigation cancels the active drag and exits deletion mode even when movement through history is unavailable. Widget IDs and captured RGB values survive history navigation. These intents are exposed in the ViewModel; the app currently has no history controls.

The ordered `PaletteConfiguration.standard` list defines stable IDs, `UInt8` RGB channels, localization keys and fallback names. Duplicate IDs retain their first occurrence. Adding or reordering entries does not change rendering or drop selection. For example, inject a new configuration at the app composition root.

```swift
import WidgetDomain
import WidgetConfiguration
import WidgetPresentation

let purple = PaletteEntry(
    color: WidgetColor(id: "purple", red: 128, green: 64, blue: 255),
    nameKey: "palette.purple",
    fallbackName: "Purple"
)
let palette = PaletteConfiguration(entries: PaletteConfiguration.standard.entries + [purple])
WidgetCanvasView(configuration: palette)
```

English is the development and fallback language, with Vietnamese and Japanese resources in the embedded `WidgetPresentation.framework`. A private framework token lets `AppStrings` locate resources through `Bundle(for:)`; OS language selection remains unchanged. Missing general strings fall back to bundled English; individual palette entries use their configured fallback name. UI and accessibility labels share resources, with a single `%@` placeholder in each widget and deletion label format. Extending languages requires corresponding `.lproj` resources, host metadata, resource tests and archive validation.

Moving existing widgets could be an additional pure operation with explicit partition rules and a new history snapshot. Persistent storage could use a versioned encoding of tree and widget values validated at the app boundary, with retention and write guarantees chosen when that feature is implemented.

## Verification and limits

The three native app-hosted unit test targets are `WidgetDomainTests` (22 tests), `WidgetConfigurationTests` (two tests) and `WidgetPresentationTests` (23 tests covering geometry, drag state, bundled strings and public-module composition). They link their relevant frameworks, use the real `WidgetLayout.app` as test host and create no production reverse dependency. Xcode can load the framework from its build-products folder during XCTest. Localization tests check the token bundle identity and compare its localized dictionaries to the actual embedded framework in the test host. Separate standalone launches verify normal app embedding and language selection. Eight app UI tests independently exercise a six-widget nested layout and outside release, landscape rotation, rapid release and rollback, a paged 29-color palette in Vietnamese, a Japanese launch and drag, repeated-color deletion and nested collapse, dense compact and rotated deletion targets, and Japanese deletion after rapid placement. The fixture launch argument exists only in Debug builds.

| Current framework implementation | Unit-only run | Full app scheme |
| --- | --- | --- |
| iPhone 15, iOS 17.4 | 47/47 | 55/55 (47 unit and eight UI tests) |

Debug and Release simulator builds passed, and actual native recordings show the opaque growth, shrink and sibling reflow. Physical-device installation, signed distribution, comprehensive manual VoiceOver and Reduce Motion testing, and multitouch interruption testing remain unverified. History is in memory, and widget repositioning remains a future extension.
