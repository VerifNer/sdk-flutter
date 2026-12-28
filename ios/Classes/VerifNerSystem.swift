import Flutter
import UIKit

/// What React Native's `Linking` gives its SDK: the app's settings page (the
/// camera was refused) and an https link (an organisation's privacy policy).
/// iOS has no NFC switch to send anyone to. Answers true when a screen opened.
enum VerifNerSystem {
  static func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let url: URL?
    switch call.method {
    case "openAppSettings":
      url = URL(string: UIApplication.openSettingsURLString)
    case "openNfcSettings":
      return result(false)
    case "openUrl":
      // Only https: the link comes from the network, and another scheme could open another app.
      guard let raw = (call.arguments as? [String: Any])?["url"] as? String,
        raw.lowercased().hasPrefix("https://")
      else { return result(false) }
      url = URL(string: raw)
    default:
      return result(FlutterMethodNotImplemented)
    }
    guard let target = url else { return result(false) }
    DispatchQueue.main.async {
      UIApplication.shared.open(target, options: [:]) { opened in result(opened) }
    }
  }
}
