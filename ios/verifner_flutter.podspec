# The native side of verifner_flutter for apps on CocoaPods (apps on the
# Swift Package Manager use verifner_flutter/Package.swift, the same
# sources): the photo crop and encoder, and the settings and links the
# screens open. The NFC chip reader is the verifner_flutter_nfc package.
Pod::Spec.new do |s|
  s.name             = 'verifner_flutter'
  s.version          = '0.1.0-alpha.2'
  s.summary          = 'VerifNer identity verification: guided document and selfie capture.'
  s.description      = 'The native side of the VerifNer Flutter SDK: photo crop and scaling.'
  s.homepage         = 'https://verifner.com'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'VerifNer' => 'contact@verifner.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'verifner_flutter/Sources/verifner_flutter/**/*.swift'
  s.dependency 'Flutter'
  s.platform         = :ios, '13.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version    = '5.9'
  s.resource_bundles = { 'verifner_flutter_privacy' => ['verifner_flutter/Sources/verifner_flutter/PrivacyInfo.xcprivacy'] }
end
