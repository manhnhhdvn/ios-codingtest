// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WidgetModules",
    defaultLocalization: "en",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "WidgetDomain", targets: ["WidgetDomain"]),
        .library(name: "WidgetConfiguration", targets: ["WidgetConfiguration"]),
        .library(name: "WidgetPresentation", targets: ["WidgetPresentation"])
    ],
    targets: [
        .target(name: "WidgetDomain"),
        .testTarget(name: "WidgetDomainTests", dependencies: ["WidgetDomain"]),
        .target(name: "WidgetConfiguration", dependencies: ["WidgetDomain"]),
        .testTarget(name: "WidgetConfigurationTests", dependencies: ["WidgetDomain", "WidgetConfiguration"]),
        .target(name: "WidgetPresentation", dependencies: ["WidgetDomain", "WidgetConfiguration"],
                resources: [.process("Resources")]),
        .testTarget(name: "WidgetPresentationTests", dependencies: ["WidgetDomain", "WidgetConfiguration", "WidgetPresentation"])
    ]
)
