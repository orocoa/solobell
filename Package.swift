// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SolobellForwarding",
    products: [
        .library(name: "ForwardingLogic", targets: ["ForwardingLogic"]),
        .executable(name: "forwarding-demo", targets: ["ForwardingDemo"]),
    ],
    targets: [
        .target(name: "ForwardingLogic"),
        .executableTarget(name: "ForwardingDemo", dependencies: ["ForwardingLogic"]),
        .testTarget(name: "ForwardingLogicTests", dependencies: ["ForwardingLogic"]),
    ]
)
