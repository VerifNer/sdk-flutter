import CoreNFC
import Flutter
import Foundation
import NFCPassportReader

/// The iOS side of verifner_flutter's `ChipReader` (lib/src/nfc/chip_reader.dart), the same as
/// the React Native SDK's: reads EF.SOD, EF.DG1 and (optionally) EF.DG2 with
/// CoreNFC. iOS shows its own NFC sheet; the person holds the top of the
/// iPhone on the document. Never logs the key or the files.
///
/// The app needs the "Near Field Communication Tag Reading" capability, and in
/// Info.plist `NFCReaderUsageDescription` plus
/// `com.apple.developer.nfc.readersession.iso7816.select-identifiers` =
/// [`A0000002471001`] (the eMRTD application). See doc/nfc.md.
final class VerifNerNfc: NSObject, FlutterStreamHandler {
  private var reading = false
  private var sink: FlutterEventSink?

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    sink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "availability":
      result(NFCTagReaderSession.readingAvailable ? "ready" : "unavailable")
    case "cancel":
      // The system sheet has its own Cancel button; a session cannot be closed from outside the reader.
      result(nil)
    case "read":
      read(call.arguments as? [String: Any] ?? [:], result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func read(_ options: [String: Any], _ result: @escaping FlutterResult) {
    guard NFCTagReaderSession.readingAvailable else {
      return result(
        FlutterError(code: "unavailable", message: "This device cannot read NFC tags", details: nil))
    }
    guard let number = options["documentNumber"] as? String,
      let birth = options["dateOfBirth"] as? String,
      let expiry = options["dateOfExpiry"] as? String
    else {
      return result(
        FlutterError(
          code: "failed", message: "documentNumber, dateOfBirth and dateOfExpiry are required",
          details: nil))
    }
    let readPortrait = options["readPortrait"] as? Bool ?? true
    Task { @MainActor in
      guard !self.reading else {
        return result(
          FlutterError(code: "busy", message: "A reading is already in progress", details: nil))
      }
      self.reading = true
      defer { self.reading = false }
      do {
        let model = try await PassportReader().readPassport(
          mrzKey: Self.accessString(number: number, birth: birth, expiry: expiry),
          tags: readPortrait ? [.COM, .SOD, .DG1, .DG2] : [.COM, .SOD, .DG1],
          skipSecureElements: true,
          // Chip Authentication would only prove anything to the phone; the server does not see it.
          skipCA: true,
          skipPACE: false,
          customDisplayMessage: { [weak self] message in
            switch message {
            case .requestPresentPassport:
              self?.progress("waiting", 0)
              return Self.text(.waiting)
            case .authenticatingWithPassport:
              self?.progress("access", 0)
              return Self.text(.access)
            case let .readingDataGroupProgress(group, percent):
              self?.progress(Self.step(group), Double(percent) / 100)
              return Self.text(.reading(percent))
            case .successfulRead:
              self?.progress("done", 1)
              return Self.text(.done)
            default:
              return nil
            }
          }
        )
        guard let sod = model.getDataGroup(.SOD)?.data, let dg1 = model.getDataGroup(.DG1)?.data
        else {
          return result(
            FlutterError(
              code: "failed", message: "The chip did not return EF.SOD and EF.DG1", details: nil))
        }
        var out: [String: Any] = [
          "sod": FlutterStandardTypedData(bytes: Data(sod)),
          "dg1": FlutterStandardTypedData(bytes: Data(dg1)),
        ]
        if readPortrait, let dg2 = model.getDataGroup(.DG2)?.data {
          out["dg2"] = FlutterStandardTypedData(bytes: Data(dg2))
        }
        result(out)
      } catch let error as NFCPassportReaderError {
        result(
          FlutterError(code: Self.code(error), message: error.localizedDescription, details: nil))
      } catch {
        result(FlutterError(code: "failed", message: error.localizedDescription, details: nil))
      }
    }
  }

  private func progress(_ step: String, _ fraction: Double) {
    DispatchQueue.main.async { self.sink?(["step": step, "fraction": fraction]) }
  }

  private static func step(_ group: DataGroupId) -> String {
    switch group {
    case .SOD: return "sod"
    case .DG2: return "dg2"
    default: return "dg1"
    }
  }

  /// The Dart `ChipReadError` names.
  private static func code(_ error: NFCPassportReaderError) -> String {
    switch error {
    case .UserCanceled, .TimeOutError: return "cancelled"
    case .InvalidMRZKey: return "accessDenied"
    case .ConnectionError: return "tagLost"
    case .NFCNotSupported: return "unavailable"
    case .TagNotValid: return "notADocumentChip"
    default: return "failed"
    }
  }

  /// The MRZ information the reader expects: each field followed by its
  /// check digit, a document number under nine characters padded with fillers.
  static func accessString(number: String, birth: String, expiry: String) -> String {
    let n = number.count < 9 ? number.padding(toLength: 9, withPad: "<", startingAt: 0) : number
    return n + checkDigit(n) + birth + checkDigit(birth) + expiry + checkDigit(expiry)
  }

  static func checkDigit(_ s: String) -> String {
    let weights = [7, 3, 1]
    var sum = 0
    for (i, c) in s.enumerated() {
      let v: Int
      if let d = c.wholeNumberValue {
        v = d
      } else if c == "<" {
        v = 0
      } else {
        v = Int(c.asciiValue ?? 55) - 55
      }
      sum += v * weights[i % 3]
    }
    return String(sum % 10)
  }

  private enum Message {
    case waiting, access, reading(Int), done
  }

  /// The text on the system sheet, French or English from the device language.
  private static func text(_ m: Message) -> String {
    let fr = Locale.preferredLanguages.first?.hasPrefix("fr") ?? false
    switch m {
    case .waiting:
      return fr
        ? "Posez le haut de l’iPhone sur la page photo du passeport (ou au dos de la carte) et ne bougez plus."
        : "Hold the top of your iPhone on the passport photo page (or the back of the card) and keep still."
    case .access:
      return fr ? "Ouverture de la puce…" : "Opening the chip…"
    case let .reading(percent):
      let filled = max(0, min(10, percent / 10))
      return (fr ? "Lecture de la puce\n" : "Reading the chip\n")
        + String(repeating: "●", count: filled) + String(repeating: "○", count: 10 - filled)
    case .done:
      return fr ? "Puce lue." : "Chip read."
    }
  }
}
