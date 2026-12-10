// swift-tools-version: 5.9
// EasyConnKit — protocol core for EasyConn/Carbit motorcycle dashes.
// Forked from https://github.com/james0058/Zoontes_Navigate (AGPL-3.0), which follows the protocol
// notes of RideScreen AA https://github.com/mgb1982/ridescreen-aa (AGPL-3.0).
import PackageDescription

let package = Package(
    name: "EasyConnKit",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "EasyConnKit", targets: ["EasyConnKit"])],
    targets: [
        .target(name: "EasyConnKit"),
        .testTarget(name: "EasyConnKitTests", dependencies: ["EasyConnKit"]),
    ]
)
