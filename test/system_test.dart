import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifner_flutter/src/native/system.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const links = ChannelSystemLinks();
  tearDown(() =>
      messenger.setMockMethodCallHandler(ChannelSystemLinks.channel, null));

  test('only an https link reaches the native side', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(ChannelSystemLinks.channel, (c) async {
      calls.add(c);
      return true;
    });
    expect(await links.openUrl('https://example.com/privacy'), isTrue);
    for (final bad in [
      'http://example.com',
      'intent://scan#Intent;end',
      'javascript:alert(1)',
      'https://',
      'tel:123',
    ]) {
      expect(await links.openUrl(bad), isFalse, reason: bad);
    }
    expect(calls.single.arguments, {'url': 'https://example.com/privacy'});
  });

  test('settings, and false without a native side', () async {
    messenger.setMockMethodCallHandler(
        ChannelSystemLinks.channel, (c) async => c.method == 'openAppSettings');
    expect(await links.openAppSettings(), isTrue);
    expect(await links.openNfcSettings(), isFalse);
    messenger.setMockMethodCallHandler(ChannelSystemLinks.channel, null);
    expect(await links.openAppSettings(), isFalse);
  });
}
