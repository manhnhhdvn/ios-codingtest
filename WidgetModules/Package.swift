// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WidgetModules",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "WidgetDomain", targets: ["WidgetDomain"])
    ],
    targets: [
        .target(name: "WidgetDomain"),
        .testTarget(name: "WidgetDomainTests", dependencies: ["WidgetDomain"])
    ]
)
