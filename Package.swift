// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "KeysideKeyboard",
  platforms: [.iOS(.v16)],
  products: [.library(name: "KeysideKeyboard", targets: ["KeysideKeyboard"])],
  targets: [
    .target(name: "KeysideKeyboard"),
    .testTarget(name: "KeysideKeyboardTests", dependencies: ["KeysideKeyboard"])
  ]
)
