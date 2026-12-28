import 'package:test/test.dart';
import 'package:verifner_example_server/signature.dart';

void main() {
  const secret = 'whsec_example';
  const body = '{"id":"evt_example","type":"verification.completed"}';
  final now = DateTime.utc(2026, 12, 28, 12);
  final t = now.millisecondsSinceEpoch ~/ 1000;

  test('a signature made with the secret passes', () {
    final header = 't=$t,v1=${sign(secret, t, body)}';
    expect(signatureOk(header, body, secret, now: now), isTrue);
    expect(
        signatureOk(' t=$t , v1=${sign(secret, t, body)} ', body, secret,
            now: now),
        isTrue,
        reason: 'spaces around the parts');
  });

  test('another body, another secret or no secret fails', () {
    final header = 't=$t,v1=${sign(secret, t, body)}';
    expect(signatureOk(header, '$body ', secret, now: now), isFalse);
    expect(signatureOk(header, body, 'whsec_other', now: now), isFalse);
    expect(signatureOk(header, body, null, now: now), isFalse);
    expect(signatureOk(null, body, secret, now: now), isFalse);
  });

  test('an old or future signature fails', () {
    for (final s in [-301, 301]) {
      final at = t + s;
      final header = 't=$at,v1=${sign(secret, at, body)}';
      expect(signatureOk(header, body, secret, now: now), isFalse);
    }
    final ok = t - 300;
    expect(
        signatureOk('t=$ok,v1=${sign(secret, ok, body)}', body, secret,
            now: now),
        isTrue,
        reason: 'the edge of the tolerance');
  });

  test('a malformed header fails', () {
    for (final h in ['', 'v1=abc', 't=abc,v1=abc', 't=$t', 't=$t,v1=']) {
      expect(signatureOk(h, body, secret, now: now), isFalse, reason: h);
    }
  });
}
