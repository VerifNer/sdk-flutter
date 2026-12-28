import Flutter
import Foundation

/// The build without the NFC reader ($VerifNerNfcEnabled is not set in the
/// app's Podfile): nothing to read with.
final class VerifNerNfc: NSObject, FlutterStreamHandler {
  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  { nil }

  func onCancel(withArguments arguments: Any?) -> FlutterError? { nil }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "availability": result("unavailable")
    case "cancel": result(nil)
    case "read":
      result(
        FlutterError(
          code: "unavailable", message: "The NFC reader is not part of this build", details: nil))
    default: result(FlutterMethodNotImplemented)
    }
  }
}
