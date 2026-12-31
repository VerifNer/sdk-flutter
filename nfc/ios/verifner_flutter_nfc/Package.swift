// swift-tools-version: 5.9
// The NFC chip reader of verifner_flutter for apps on the Swift Package
// Manager (verifner_flutter_nfc.podspec is the same for apps still on
// CocoaPods). CoreNFC passport reading needs iOS 15.

import PackageDescription

let package = Package(
  name: "verifner_flutter_nfc",
  platforms: [
    .iOS("15.0")
  ],
  products: [
    .library(name: "verifner-flutter-nfc", targets: ["verifner_flutter_nfc"])
  ],
  dependencies: [
    // ICAO 9303 over CoreNFC: BAC, PACE, secure messaging. MIT.
    .package(url: "https://github.com/AndyQ/NFCPassportReader.git", .upToNextMajor(from: "2.3.1"))
  ],
  targets: [
    .target(
      name: "verifner_flutter_nfc",
      dependencies: [
        .product(name: "NFCPassportReader", package: "NFCPassportReader")
      ],
      resources: [
        .process("PrivacyInfo.xcprivacy")
      ]
    )
  ]
)
