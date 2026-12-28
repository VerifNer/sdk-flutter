Pod::Spec.new do |s|
  s.name             = 'verifner_flutter'
  s.version          = '0.1.0-alpha.1'
  s.summary          = 'VerifNer identity verification: guided document and selfie capture.'
  s.description      = 'The native side of the VerifNer Flutter SDK: photo crop and scaling, and the NFC chip reader.'
  s.homepage         = 'https://verifner.com'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'VerifNer' => 'contact@verifner.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'Flutter'
  s.platform         = :ios, '13.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version    = '5.0'
  s.resource_bundles = { 'verifner_flutter_privacy' => ['Resources/PrivacyInfo.xcprivacy'] }
end
