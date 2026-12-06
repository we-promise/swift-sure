// swift-tools-version: 6.0
import PackageDescription

// Code the app and its FinanceKit background extension both need: the backend
// access gate and gated transport, and the Wallet publisher. It is a package
// so each target links one module instead of compiling a hand-picked list of
// the app's files.
let package = Package(
  name: "SureKit",
  platforms: [.iOS(.v18), .macOS(.v15)],
  products: [
    .library(name: "SureKit", targets: ["SureKit"])
  ],
  targets: [
    .target(
      name: "SureKit",
      swiftSettings: [
        // Matches the app targets, which compile FinanceKit code for iOS only.
        .define("FINANCEKIT_ENABLED", .when(platforms: [.iOS])),
        .swiftLanguageMode(.v5),
      ]
    )
  ]
)
