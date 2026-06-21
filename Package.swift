// swift-tools-version: 6.0
import PackageDescription

// Location of Ultraleap's LeapSDK (shipped with the tracking runtime). LeapC
// itself is closed-source and cannot be redistributed, so the end user installs
// the runtime once; we link against it. Hyperion ships the SDK inside its app
// bundle; the older Gemini runtime used /Library/Application Support/Ultraleap.
// Override with LEAPSDK_PATH if yours lives elsewhere.
let leapSDKPath = Context.environment["LEAPSDK_PATH"]
    ?? "/Applications/Ultraleap Hand Tracking.app/Contents/LeapSDK"

let package = Package(
    name: "LeapMac",
    platforms: [.macOS(.v14)],
    products: [
        // Pure-Swift, hardware-agnostic. Build & test these on any Mac.
        .library(name: "LeapCore", targets: ["LeapCore"]),
        .library(name: "LeapGestures", targets: ["LeapGestures"]),
        // Maps gestures to macOS actions (keystrokes / shell / Shortcuts).
        .library(name: "LeapBindings", targets: ["LeapBindings"]),
        // Hardware-coupled. Requires the Ultraleap runtime to be installed.
        .library(name: "LeapDriver", targets: ["LeapDriver"]),
        .executable(name: "leap-monitor", targets: ["leap-monitor"]),
        .executable(name: "leap-bind", targets: ["leap-bind"]),
        .executable(name: "LeapMacApp", targets: ["LeapMacApp"]),
    ],
    targets: [
        // MARK: Pure Swift (no LeapC dependency) ----------------------------
        .target(
            name: "LeapCore"
        ),
        .target(
            name: "LeapGestures",
            dependencies: ["LeapCore"]
        ),
        .testTarget(
            name: "LeapGesturesTests",
            dependencies: ["LeapGestures", "LeapCore"]
        ),
        .target(
            name: "LeapBindings",
            dependencies: ["LeapCore", "LeapGestures"]
        ),
        .testTarget(
            name: "LeapBindingsTests",
            dependencies: ["LeapBindings", "LeapGestures", "LeapCore"]
        ),

        // MARK: Hardware-coupled (needs installed Ultraleap runtime) --------
        .systemLibrary(
            name: "CLeapC",
            path: "Sources/CLeapC"
        ),
        .target(
            name: "LeapDriver",
            dependencies: ["LeapCore", "CLeapC"],
            swiftSettings: [
                // Let the clang importer find <LeapC.h> via the CLeapC shim.
                .unsafeFlags(["-Xcc", "-I\(leapSDKPath)/include"])
            ],
            linkerSettings: [
                .unsafeFlags([
                    "-L\(leapSDKPath)/lib",
                    // libLeapC's install name is @rpath/libLeapC.6.dylib.
                    "-Xlinker", "-rpath", "-Xlinker", "\(leapSDKPath)/lib",
                ])
            ]
        ),
        .executableTarget(
            name: "leap-monitor",
            dependencies: ["LeapDriver", "LeapGestures", "LeapCore"]
        ),
        .executableTarget(
            name: "leap-bind",
            dependencies: ["LeapDriver", "LeapGestures", "LeapCore", "LeapBindings"]
        ),
        .executableTarget(
            name: "LeapMacApp",
            dependencies: ["LeapDriver", "LeapGestures", "LeapCore", "LeapBindings"]
        ),
    ]
)
