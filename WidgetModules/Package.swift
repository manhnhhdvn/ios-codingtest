// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WidgetModules",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "WidgetDomain", targets: ["WidgetDomain"]),
        .library(name: "WidgetConfiguration", targets: ["WidgetConfiguration"])
    ],
    targets: [
        .target(name: "WidgetDomain"),
        .testTarget(name: "WidgetDomainTests", dependencies: ["WidgetDomain"]),
        .target(name: "WidgetConfiguration", dependencies: ["WidgetDomain"]),
        .testTarget(name: "WidgetConfigurationTests", dependencies: ["WidgetDomain", "WidgetConfiguration"])
    ]
)
