import Flutter
import Foundation

/// The NFC chip reader of verifner_flutter, in its own package so that only
/// the apps that read chips carry NFCPassportReader, OpenSSL and the iOS 15
/// minimum. It answers the channels verifner_flutter's `ChipReader` calls;
/// without this package nobody answers them and `availability()` says
/// unavailable.
public class VerifNerNfcPlugin: NSObject, FlutterPlugin {
  private static let nfc = VerifNerNfc()

  public static func register(with registrar: FlutterPluginRegistrar) {
    FlutterMethodChannel(name: "com.verifner.flutter/nfc", binaryMessenger: registrar.messenger())
      .setMethodCallHandler { call, result in nfc.handle(call, result: result) }
    FlutterEventChannel(
      name: "com.verifner.flutter/nfc/progress", binaryMessenger: registrar.messenger()
    ).setStreamHandler(nfc)
  }
}
