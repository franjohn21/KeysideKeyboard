// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "KeysideKeyboard",
  platforms: [.iOS(.v16)],
  products: [.library(name: "KeysideKeyboard", targets: ["KeysideKeyboard"])],
  dependencies: [
    .package(url: "https://github.com/KeyboardKit/KeyboardKit.git", exact: "11.3.3")
  ],
  targets: [
    .target(name: "KeysideKeyboard", dependencies: [
      .product(name: "KeyboardKit", package: "KeyboardKit", condition: .when(platforms: [.iOS]))
    ]),
    .testTarget(name: "KeysideKeyboardTests", dependencies: ["KeysideKeyboard"])
  ]
)
