# The native side of verifner_flutter: the photo crop and encoder, always
# built, and the NFC chip reader, off by default. An app turns the reader on
# at the top of its ios/Podfile, then runs pod install:
#   $VerifNerNfcEnabled = true
# (or VERIFNER_NFC=1 in the environment). Off, only a stub is compiled: no
# NFCPassportReader, and iOS 13 stays the minimum. See docs/nfc.md.
nfc_enabled = (defined?($VerifNerNfcEnabled) && $VerifNerNfcEnabled) || ENV["VERIFNER_NFC"] == "1"

Pod::Spec.new do |s|
  s.name             = 'verifner_flutter'
  s.version          = '0.1.0-alpha.1'
  s.summary          = 'VerifNer identity verification: guided document and selfie capture.'
  s.description      = 'The native side of the VerifNer Flutter SDK: photo crop and scaling, and the NFC chip reader.'
  s.homepage         = 'https://verifner.com'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'VerifNer' => 'contact@verifner.com' }
  s.source           = { :path => '.' }
  s.source_files     = ['Classes/*.swift', nfc_enabled ? 'Classes/nfc/*.swift' : 'Classes/nonfc/*.swift']
  s.dependency 'Flutter'
  # CoreNFC passport reading needs iOS 15.
  s.platform         = :ios, nfc_enabled ? '15.0' : '13.0'
  if nfc_enabled
    # ICAO 9303 over CoreNFC: BAC, PACE, secure messaging. MIT.
    s.dependency 'NFCPassportReader', '~> 2.1'
  end
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version    = '5.9'
  s.resource_bundles = { 'verifner_flutter_privacy' => ['Resources/PrivacyInfo.xcprivacy'] }
end
