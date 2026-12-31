// swift-tools-version: 5.9
// The native side of verifner_flutter for apps on the Swift Package Manager
// (verifner_flutter.podspec is the same for apps still on CocoaPods): the
// photo crop and encoder, and the settings and links the screens open. The
// NFC chip reader is the verifner_flutter_nfc package.

import PackageDescription

let package = Package(
  name: "verifner_flutter",
  platforms: [
    .iOS("13.0")
  ],
  products: [
    .library(name: "verifner-flutter", targets: ["verifner_flutter"])
  ],
  dependencies: [],
  targets: [
    .target(
      name: "verifner_flutter",
      dependencies: [],
      resources: [
        .process("PrivacyInfo.xcprivacy")
      ]
    )
  ]
)
