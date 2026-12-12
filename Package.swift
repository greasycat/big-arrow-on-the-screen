// swift-tools-version: 6.0
import PackageDescription

/// The geometry core and the CLI build everywhere. On macOS the CLI draws with AppKit and finds
/// targets with Accessibility; on Linux it renders with cairo and Pango and asks Hyprland.
var targets: [Target] = [
    .target(name: "BigArrowCore"),
    .testTarget(
        name: "BigArrowCoreTests",
        dependencies: ["BigArrowCore"],
        resources: [.copy("Fixtures")]
    )
]

#if os(macOS)
let platformModules: [Target.Dependency] = ["BigArrowOverlay", "BigArrowTargeting"]
targets += [
    .target(name: "BigArrowOverlay", dependencies: ["BigArrowCore"]),
    .target(name: "BigArrowTargeting", dependencies: ["BigArrowCore"]),
    .testTarget(
        name: "IntegrationTests",
        dependencies: ["BigArrowCore", "BigArrowOverlay", "bigarrow"]
    )
]
#else
let platformModules: [Target.Dependency] = ["BigArrowCairo", "BigArrowHyprland", "BigArrowWayland"]
targets += [
    .systemLibrary(name: "CCairo", pkgConfig: "pangocairo", providers: [.apt(["libpango1.0-dev"])]),
    .target(name: "CWayland", linkerSettings: [.linkedLibrary("wayland-client")]),
    .target(name: "BigArrowCairo", dependencies: ["BigArrowCore", "CCairo"]),
    .target(name: "BigArrowWayland", dependencies: ["BigArrowCore", "BigArrowCairo", "CWayland"]),
    .target(name: "BigArrowHyprland", dependencies: ["BigArrowCore"]),
    .testTarget(name: "BigArrowCairoTests", dependencies: ["BigArrowCairo", "BigArrowCore", "CCairo"]),
    .testTarget(name: "LinuxScreenTests", dependencies: ["bigarrow"])
]
#endif

targets.append(.executableTarget(
    name: "bigarrow",
    dependencies: ["BigArrowCore"] + platformModules + [.product(name: "ArgumentParser", package: "swift-argument-parser")]
))

let package = Package(
    name: "big-arrow-on-the-screen",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "bigarrow", targets: ["bigarrow"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.5.0")
    ],
    targets: targets
)
