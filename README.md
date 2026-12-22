# Widget Layout

[English](README.md) | [日本語](README.ja.md) | [Tiếng Việt](README.vi.md)

A SwiftUI app for arranging widgets on an adaptive square canvas. Drag colors from the palette to fill, split and redistribute the layout. The app supports iOS 17 and later.

[Watch the native interaction demo (MP4)](docs/demo.mp4). The 16.5-second clip is trimmed from a native UI test recording.

## Features

- Live drop previews, rollback on outside release, nested equal subdivisions and reusable colors.
- Adaptive canvas, 50 pt color controls and pagination for larger palettes.
- English, Vietnamese and Japanese localization, accessibility labels, Dynamic Type and Reduce Motion support.

## Architecture

The app uses MVVM and three local Swift Package Manager libraries. Domain manages the pure layout model and history, Configuration defines the palette, and Presentation handles geometry, state and SwiftUI rendering.

```text
WidgetLayout -> WidgetPresentation
WidgetLayout -> WidgetConfiguration
WidgetLayout -> WidgetDomain
WidgetPresentation -> WidgetConfiguration
WidgetPresentation -> WidgetDomain
WidgetConfiguration -> WidgetDomain
```

See [layout design](docs/design.md) for the model, algorithms, interaction and extension decisions.

## Run and test

Use macOS with Xcode and an installed iOS 17 or newer simulator. Swift tools 5.9 or later are required. Local verification used Xcode 27.2. The app has no third-party Swift dependencies. The complete implementation is on `develop`.

```sh
git clone --branch develop https://github.com/manhnhhdvn/ios-codingtest.git
cd ios-codingtest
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

You can also open `WidgetLayout.xcodeproj` in Xcode and run the shared `WidgetLayout` scheme. Local verification passed 36 unit tests and five UI tests in separate runs on iOS 17.0, iOS 17.4 and iPadOS 27.2 simulators.

## CI and archive

- [CI workflow](.github/workflows/ci.yml) runs package tests and builds the Debug simulator app when a same-repository `develop` to `main` PR is opened.
- [Archive workflow](.github/workflows/archive.yml) builds and validates an unsigned iOS Release archive after that PR is merged, then retains the compressed artifact for one day.

The local equivalents passed. Hosted runs, artifact upload and final integration into `main` remain pending. See [CI and archive instructions](docs/ci.md) and the optional [offline Secrets Manager mock](tools/mock-secrets/README.md).
