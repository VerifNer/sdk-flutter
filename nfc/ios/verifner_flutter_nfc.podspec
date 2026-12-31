# The NFC chip reader of verifner_flutter for apps on CocoaPods (apps on the
# Swift Package Manager use verifner_flutter_nfc/Package.swift, the same
# sources). CoreNFC passport reading needs iOS 15: the app's Podfile says
# platform :ios, '15.0'. See doc/nfc.md in the repository.
Pod::Spec.new do |s|
  s.name             = 'verifner_flutter_nfc'
  s.version          = '0.1.0-alpha.1'
  s.summary          = 'VerifNer identity verification: the NFC chip reader.'
  s.description      = 'Reads the chip of a passport or ID card for the VerifNer Flutter SDK.'
  s.homepage         = 'https://verifner.com'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'VerifNer' => 'contact@verifner.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'verifner_flutter_nfc/Sources/verifner_flutter_nfc/**/*.swift'
  s.dependency 'Flutter'
  # ICAO 9303 over CoreNFC: BAC, PACE, secure messaging. MIT.
  s.dependency 'NFCPassportReader', '~> 2.3'
  s.platform         = :ios, '15.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version    = '5.9'
  s.resource_bundles = { 'verifner_flutter_nfc_privacy' => ['verifner_flutter_nfc/Sources/verifner_flutter_nfc/PrivacyInfo.xcprivacy'] }
end
