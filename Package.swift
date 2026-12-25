// swift-tools-version:5.10
import PackageDescription
let package = Package(
    name: "Ping",
    platforms: [.macOS(.v14)],
    // Emulador de terminal (MIT). 1.21.0 es la última que compila con Swift 6.1.
    dependencies: [.package(url: "https://github.com/migueldeicaza/SwiftTerm.git", exact: "1.21.0")],
    targets: [
        .target(name: "PingCore"),
        .executableTarget(name: "Ping", dependencies: ["PingCore", "SwiftTerm"]),
        .executableTarget(name: "ping-hook", dependencies: ["PingCore"]),
    ]
)
