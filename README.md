# Widget Layout

[English](README.md) | [日本語](README.ja.md) | [Tiếng Việt](README.vi.md)

A SwiftUI proof of concept for an adaptive widget canvas on iOS 17 and later. Drag a color from the bottom palette onto the centered square to create a widget. A first widget fills the canvas. Subsequent drops split or redistribute the available space. The layout previews changes during a drag, and each color can be used more than once.

[Watch the native interaction demo (MP4)](docs/demo.mp4). The clip is a continuous segment trimmed from a native UI test recording. It shows opaque preview growth, rollback on an outside release, sibling resizing and the final six-widget layout with blue used twice.

## Run and test

The complete implementation is on `develop` while integration into `main` is deferred. Use macOS with Xcode and an installed iOS 17 or newer simulator runtime. The Swift package declares Swift tools 5.9. The app and its native tests use Apple SDKs and local Swift package products, with no third-party Swift dependencies. Local verification used Xcode 27.2.

```sh
git clone --branch develop https://github.com/manhnhhdvn/ios-codingtest.git
cd ios-codingtest
```

Open `WidgetLayout.xcodeproj` in Xcode, select the shared `WidgetLayout` scheme and choose an iPhone or iPad simulator. Use Cmd+R to run the app and Cmd+U to run native UI tests.

From the repository root, list available simulators and substitute the UUID of a suitable iOS simulator. The commands below build the Debug app, run all module unit tests and run the app's UI tests as separate operations.

```sh
xcrun simctl list devices available
SIMULATOR_ID="<simulator UUID>"

xcodebuild build -project WidgetLayout.xcodeproj -scheme WidgetLayout \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO

(
  cd WidgetModules
  xcodebuild test -scheme WidgetModules-Package \
    -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
    -parallel-testing-enabled NO
)

xcodebuild test -project WidgetLayout.xcodeproj -scheme WidgetLayout \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -parallel-testing-enabled NO
```

The package scheme runs 36 unit tests across the three modules. The app scheme runs five XCUITests. Both schemes use native iOS simulators.

## Architecture

A Model-View approach was sufficient for the first single-screen design, but placing layout, gesture state, palette geometry and rendering in the view made responsibilities harder to test independently. MVVM keeps the pure layout model and moves feature state management to an observable view model. Local Swift Package Manager targets enforce the module dependencies and allow unit tests to run without the application target.

| Module or target | Responsibility |
| --- | --- |
| `WidgetLayout` (app) | Application lifecycle and feature composition with a palette configuration. |
| `WidgetDomain` | Immutable widget values, the partition tree, pure drop and frame calculations, and in-memory history. |
| `WidgetConfiguration` | Ordered palette entries, stable color IDs, localization keys and default names. |
| `WidgetPresentation` | Canvas geometry, one observable view model for layout and drag intents, SwiftUI components, and localized resources. |

The manifest at [WidgetModules/Package.swift](WidgetModules/Package.swift) defines three library products. Dependency direction is explicit.

```text
WidgetLayout -> WidgetPresentation
WidgetLayout -> WidgetConfiguration
WidgetLayout -> WidgetDomain
WidgetPresentation -> WidgetConfiguration
WidgetPresentation -> WidgetDomain
WidgetConfiguration -> WidgetDomain
```

The app imports `WidgetDomain` to construct custom color values in Debug UI tests. Domain itself depends only on system frameworks. Presentation accesses the Domain's public value and operation APIs. The partition topology, gesture session, geometry and rendering details remain internal to their responsible modules. `WidgetCanvasView(configuration:)` is the public feature entry point.

A single application module would be simpler to set up, while the local package gives each layer a real compile-time boundary and dedicated tests. A full Clean Architecture with repositories, separate use-case objects and a dependency injection container can be useful for features with data sources or substantial shared workflows. This PoC has no persistence layer or network data source, so concrete values and initializer injection are sufficient.

## Q1. Layout representation

`WidgetLayout` stores an optional ordered recursive tree. A leaf holds an immutable `Widget` with a UUID and a captured `WidgetColor` value. A group has an axis and at least two children sharing equal space along that axis. Horizontal groups arrange children left to right. Vertical groups arrange them top to bottom. Neighboring levels of groups alternate axes.

A flat array of rectangles makes nested resizing difficult because it does not store relationships between tiles. A binary split tree naturally expresses hierarchy, but repeated equal splits yield unequal thirds. An ordered n-ary tree explicitly stores the relationships and lets a third sibling share available space equally. Inserting into a group can resize its existing siblings and descendants. Arbitrary overlapping or non-partitioned layouts are outside this design.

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

The root and its descendants are values. Frames, gesture state and identity generation are kept outside the tree. See [the layout module PR](https://github.com/manhnhhdvn/ios-codingtest/pull/2).

## Q2. Frame calculation

`frames(in:)` recursively divides a supplied canvas rectangle into equal children along each group's axis. Successive boundaries use fractions of the parent span, ending at the parent's maximum. Every leaf produces a widget and its frame in display order. The same algorithm handles the normalized unit square and the actual canvas rectangle.

Valid frames cover the canvas with disjoint interiors and no gaps. Rounded corners are visual and do not change the partition. An empty tree or a rectangle with invalid or unrepresentable bounds produces no frames. A subdivision that collapses or cannot be represented equally invalidates the complete frame result. Relative numerical precision is checked within `1e-9`. `WidgetGeometry.isRepresentable(_:)` shares the bounds validation between Domain and Presentation.

## Q3. Pure drop operation

`dropping(_:at:)` receives a widget whose UUID is supplied by the caller and a canvas-local normalized point in the closed range [0, 1] on both axes. It returns a new layout without changing the original.

- An initial valid drop fills the whole canvas. Nonfinite coordinates, outside coordinates and duplicate IDs return the original layout.
- The target is the existing leaf containing the point. A shared seam belongs to the following sibling, while the outer maximum edge remains inclusive.
- The nearest edge is chosen using fractional distances within the target leaf. A tie within `1e-12` of the minimum is resolved in the order bottom, trailing, top, leading.
- If the target's immediate parent has the chosen axis, the new widget is inserted before or after the target in that group. Otherwise, the target becomes a new two-child group.
- If any resulting leaf is smaller than 1/12 of the canvas width or height, the entire insertion is rejected (tolerance `1e-9`). This also protects existing nested widgets from becoming too small.

`CanvasMetrics` first checks actual inclusive canvas bounds, then normalizes and clamps numerical roundoff for inside points only. The pure operation therefore retains its strict coordinate contract. The view model also rejects proposed layouts whose frames cannot be represented in the actual canvas.

## Q4. App and interaction

The square uses the available safe-area width and the height remaining above the bottom palette. All placement and source hit testing use the same geometry. The default palette contains Sky Blue, Hot Pink, Bright Yellow, Lime Green and Vibrant Orange. It uses fixed 50 pt circles and adaptive spacing. When all entries cannot fit, 44 pt previous and next buttons make every entry reachable in order. An empty palette frees the space reserved for the palette, which can enlarge the canvas. An area too small to fit the controls hides the palette until space is available.

`CanvasViewModel` uses iOS 17 Observation and owns the committed history and one active drag session. A native drag recognizer captures the configured value and a new UUID when a drag begins. The view model derives each preview from the committed snapshot with the pure drop operation. A rejected preview restores the committed layout and targets a floating 50 pt circle. Ending recomputes from the final location and current geometry, then promotes the same UUID immediately on acceptance. Releasing outside preserves the committed layout. Matching tokens ensure a cancelled or stale event cannot change a later session.

The active shape, preview tile and committed tile are the same item in one render collection. Geometry changes animate for approximately 0.2 seconds, including the roundedness change from a floating circle to a 36 pt corner radius tile, movement between targets and sibling resizing. This keeps the widget opaque throughout the fill and reversal, and the empty greeting remains behind it until placement. The active shadow uses black at 50% opacity, radius 10 and vertical offset 2 pt. Floating location changes follow the touch directly, and Reduce Motion disables placement animation.

The greeting supports Dynamic Type with a compact layout and scrolling fallback. Palette and tile labels use localized accessibility strings, and assistive activation of a palette control places its color at the center through the same operation. The native gesture, adaptive canvas and motion implementation are in [the canvas PR](https://github.com/manhnhhdvn/ios-codingtest/pull/8).

## Extending the palette and language

`PaletteConfiguration.standard` is the ordered default list. A color has a stable ID and three `UInt8` RGB channels. An entry supplies a name key and English fallback. Adding, reordering or replacing entries does not change drop selection or rendering logic. Duplicate IDs retain the first entry.

For example, inject a new configuration at the composition root.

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

English is the development and fallback language. Vietnamese and Japanese resources are also included in the `WidgetPresentation` package bundle. The UI follows the system's language selection, and `AppStrings` uses `Bundle.module` for resource lookup. Add `palette.purple` to the localized resources to translate the new entry. Missing interface strings use the bundled English text, and missing palette entry translations use the configured fallback name. The UI and accessibility labels share the same string resources. The widget label uses one `%@` placeholder for the localized color name.

A new supported language also needs an `.lproj` resource folder, the host application's supported localization metadata and an update to the bundled-resource tests and archive validation. See [the localization PR](https://github.com/manhnhhdvn/ios-codingtest/pull/9).

## History and further extension

`LayoutHistory.current` is the only committed layout. History retains up to 50 previous snapshots and supports undo, redo and undoable reset to an empty layout. Accepted placements commit once. Preview, cancellation, rejection and no-op transitions preserve history, including redo. A new committed change after undo clears redo. Snapshots preserve widget IDs and captured RGB values. The view model exposes these intents and cancels any active session before navigation, even if the navigation operation is unavailable. History is ready for future controls through [the history API](https://github.com/manhnhhdvn/ios-codingtest/pull/4); the current interface has only palette and canvas controls.

Deletion or moving a committed widget can be a new pure domain operation with explicit collapse and canonicalization rules, then commit the resulting snapshot through history. If persistence is needed, a versioned representation of the tree and widget values can be decoded and validated at the application boundary. Retention and disk-write guarantees can be chosen together with that feature. History is in memory for this PoC.

## CI and unsigned archive

Feature and documentation PRs target `develop`. A final integration PR from `develop` to `main` will use the following two GitHub Actions workflows. Both require the head and base to belong to this repository, use a single standard `macos-26` runner with a 15-minute job timeout, and keep checkout credentials out of subsequent steps. Both check out and verify the exact event revision.

| Workflow | Trigger and purpose |
| --- | --- |
| [iOS CI](.github/workflows/ci.yml) | Opening the integration PR runs native package unit tests on a dynamically selected available iPhone simulator and builds the unsigned Debug simulator app at the PR head SHA. Native UI tests run separately during local QA. |
| [iOS unsigned archive](.github/workflows/archive.yml) | Closing the integration PR after a successful merge builds an unsigned Release device archive at the merge commit SHA, validates and compresses it, and uploads only the resulting ZIP. |

Pushes, feature PRs into `develop`, PR synchronization and reopening do not start these jobs. A closed, unmerged PR also does not trigger an archive job. In the event of a failure, investigate it locally before authorizing a retry. There are no runner caches or CI test artifacts.

The archive uses generic iOS device build settings with signing disabled. The validation checks the expected app files and identifier, arm64 architecture, iOS Mach-O platform and minimum version, absence of signing material and Debug-only fixture markers, and exact English, Vietnamese and Japanese resource values. The workflow omits the optional dSYM to avoid retaining private build paths in the intended artifact. Only the validated archive is compressed, with a maximum ZIP size of 50 MB and one day of artifact retention. The unsigned archive demonstrates the build and packaging process. Device distribution would require a separate authorized signing and export process. No signed IPA or App Store deployment is produced.

Standard GitHub-hosted runner compute is free for public repositories under the current GitHub policy. Artifact storage has its own allowance (currently 500 MB on GitHub Free), shared with GitHub Packages. Check remaining storage and billing limits before authorizing the final workflow runs. The public repository's artifact must contain only the validated app archive and its standard metadata. See [GitHub-hosted runners](https://docs.github.com/en/actions/reference/runners/github-hosted-runners), [GitHub Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions) and [included product usage](https://docs.github.com/en/billing/reference/product-usage-included).

### Reproduce the unsigned archive locally

From the repository root on macOS, use the same archive and validation settings as the workflow. Python 3 is required for the standard-library validation script; it uses the platform command-line tools. The output is written in a temporary directory outside the checkout.

```sh
ARCHIVE_DIR="$(mktemp -d)"

xcodebuild archive \
  -project WidgetLayout.xcodeproj \
  -scheme WidgetLayout \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE_DIR/WidgetLayout.xcarchive" \
  -derivedDataPath "$ARCHIVE_DIR/archive-derived-data" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" DEVELOPMENT_TEAM="" \
  DEBUG_INFORMATION_FORMAT=dwarf STRIP_INSTALLED_PRODUCT=YES

python3 .github/scripts/prepare_archive.py \
  "$ARCHIVE_DIR/WidgetLayout.xcarchive" \
  "$ARCHIVE_DIR/WidgetLayout.xcarchive.zip"

printf '%s\n' "$ARCHIVE_DIR/WidgetLayout.xcarchive.zip"
```

The validator fails on an unexpected archive file, invalid device binary, signed or mismatched app, incorrect resources or oversize output. This local command does not upload any files.

## Offline signing-material retrieval mock

The optional [mock Secrets Manager tests](tools/mock-secrets/README.md) use Boto3 and Moto to demonstrate retrieving a generated dummy JSON secret and handling a missing resource. They run in an isolated Python environment, block actual network requests during testing and use no real AWS credentials or signing material. The app, Swift package and hosted workflows have no dependency on this tool. The test was verified on macOS with Python 3.12; Windows PowerShell setup instructions are included for local execution.

## Verification and scope

The native module suite consists of 16 Domain tests (layout and history), two Configuration tests (palette metadata and duplicate entries), and 18 Presentation tests (geometry and paging, drag state, bundled localization, and public-module composition). The five native UI tests exercise a six-widget nested layout and outside release, landscape rotation, rapid release and preview rollback, a paged 29-color palette in Vietnamese, and a Japanese-language launch and drag. The extended palette launch argument is compiled into Debug builds only.

The following are independent local verification results for the merged implementation. Package and app UI counts come from separate test runs.

| Check | Environment and result | Related PR |
| --- | --- | --- |
| Module unit tests and native UI tests | iPhone SE (3rd generation), iOS 17.0: 36/36 unit tests and 5/5 UI tests passed. | [#9](https://github.com/manhnhhdvn/ios-codingtest/pull/9) |
| Module unit tests and native UI tests | iPad (A16), iPadOS 27.2: 36/36 unit tests and 5/5 UI tests passed. | [#9](https://github.com/manhnhhdvn/ios-codingtest/pull/9) |
| App build and animation | Debug and Release simulator builds passed; native gesture recordings show opaque growth, shrink, sibling reflow and rapid handoff. | [#8](https://github.com/manhnhhdvn/ios-codingtest/pull/8), [#9](https://github.com/manhnhhdvn/ios-codingtest/pull/9) |
| CI workflow | Local package tests (36/36), unsigned Debug simulator build, workflow lint and trigger checks passed. | [#10](https://github.com/manhnhhdvn/ios-codingtest/pull/10) |
| Archive workflow | Actual unsigned Release device archive, metadata, resource validation, compression and negative validation checks passed locally. The compressed archive was approximately 90 KB. | [#11](https://github.com/manhnhhdvn/ios-codingtest/pull/11) |
| Offline mock | macOS Python 3.12, 2/2 unit tests and environment isolation checks passed. | [#12](https://github.com/manhnhhdvn/ios-codingtest/pull/12) |

The GitHub-hosted CI and artifact upload remain unverified. Neither workflow has run yet, and final integration into `main` is deferred. Physical-device installation, signed export and distribution, exhaustive manual testing of VoiceOver, Reduce Motion and multitouch interruptions, and Windows mock execution remain unverified.

## AI-assisted development

Manh Nguyen directed the project, clarified its requirements, guided architecture and interaction design decisions, and set the review and validation expectations. AI Planner, Developer, Reviewer and QA roles collaborated in separate sessions, with a Secretary coordinating handoffs. Review and QA were performed separately, with findings and validation evidence tied to the exact candidate commit SHAs.

Using a previously working version as the technical baseline, the repository history was reconstructed from the original starting point into incremental, focused PRs. Candidates passed separate review and appropriate QA before integration. PR comments report the AI roles' findings and evidence through Manh Nguyen's personal GitHub account. The independence of the checks comes from separate AI sessions and their evidence.
