import Flutter
import Foundation

/// The package's native side: the photo work of `VerifNerImage`, off the
/// main thread, the NFC chip reader (`VerifNerNfc`), a stub unless the app
/// turned it on, and the settings and links the screens open
/// (`VerifNerSystem`).
public class VerifNerPlugin: NSObject, FlutterPlugin {
  private static let nfc = VerifNerNfc()

  // One at a time, in order: the clean-up below runs before any crop.
  private let queue = DispatchQueue(label: "com.verifner.flutter.image")

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "com.verifner.flutter/image", binaryMessenger: registrar.messenger())
    let instance = VerifNerPlugin()
    instance.queue.async { VerifNerImage.clear() }
    registrar.addMethodCallDelegate(instance, channel: channel)

    FlutterMethodChannel(name: "com.verifner.flutter/nfc", binaryMessenger: registrar.messenger())
      .setMethodCallHandler { call, result in nfc.handle(call, result: result) }
    FlutterEventChannel(
      name: "com.verifner.flutter/nfc/progress", binaryMessenger: registrar.messenger()
    ).setStreamHandler(nfc)

    FlutterMethodChannel(name: "com.verifner.flutter/system", binaryMessenger: registrar.messenger())
      .setMethodCallHandler { call, result in VerifNerSystem.handle(call, result: result) }
  }

  private func number(_ args: [String: Any], _ key: String) throws -> Double {
    guard let n = args[key] as? NSNumber else { throw VerifNerImage.Failure("missing \(key)") }
    return n.doubleValue
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = (call.arguments as? [String: Any]) ?? [:]
    let work: () throws -> Any
    switch call.method {
    case "crop":
      work = {
        guard let path = args["path"] as? String else { throw VerifNerImage.Failure("missing path") }
        return try VerifNerImage.crop(
          path,
          region: CGRect(
            x: try self.number(args, "x"), y: try self.number(args, "y"),
            width: try self.number(args, "width"), height: try self.number(args, "height")),
          outW: Int(try self.number(args, "outWidth").rounded()),
          outH: Int(try self.number(args, "outHeight").rounded()),
          quality: try self.number(args, "quality"))
      }
    case "size":
      work = {
        guard let path = args["path"] as? String else { throw VerifNerImage.Failure("missing path") }
        return try VerifNerImage.size(path)
      }
    case "encodeJpeg":
      work = {
        guard let rgba = args["rgba"] as? FlutterStandardTypedData else {
          throw VerifNerImage.Failure("missing rgba")
        }
        let data = try VerifNerImage.encodeJpeg(
          rgba.data, width: Int(try self.number(args, "width")),
          height: Int(try self.number(args, "height")), quality: try self.number(args, "quality"))
        return FlutterStandardTypedData(bytes: data)
      }
    case "clear":
      work = {
        VerifNerImage.clear()
        return true
      }
    default:
      result(FlutterMethodNotImplemented)
      return
    }
    queue.async {
      do {
        let value = try work()
        DispatchQueue.main.async { result(value) }
      } catch {
        // Never the path or the picture: only what went wrong.
        DispatchQueue.main.async {
          result(
            FlutterError(code: "image_failed", message: error.localizedDescription, details: nil))
        }
      }
    }
  }
}
