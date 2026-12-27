// swift-tools-version: 5.10
import PackageDescription

// Logik ohne Oberfläche: läuft in der App und lässt sich mit `swift test` auch ohne iPhone prüfen.
#if os(Linux)
let sqliteTargets: [Target] = [.systemLibrary(name: "CSQLite", pkgConfig: "sqlite3")]
let sqliteDependencies: [Target.Dependency] = ["CSQLite"]
#else
let sqliteTargets: [Target] = []
let sqliteDependencies: [Target.Dependency] = []
#endif

let package = Package(
    name: "A31Core",
    platforms: [.iOS("18.0"), .macOS(.v14)],
    products: [.library(name: "A31Core", targets: ["A31Core"])],
    targets: sqliteTargets + [
        .target(name: "A31Core", dependencies: sqliteDependencies),
        .testTarget(name: "A31CoreTests", dependencies: ["A31Core"]),
    ]
)
