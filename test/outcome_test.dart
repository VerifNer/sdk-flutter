// Kept in step with the React Native SDK's src/__tests__/outcome.test.ts.
import 'package:flutter_test/flutter_test.dart';
import 'package:verifner_flutter/src/core/outcome.dart';
import 'package:verifner_flutter/src/l10n/copy.dart';
import 'package:verifner_flutter/verifner_flutter.dart'
    show PrecheckAnswer, Side;

void main() {
  test('every API error says what to do next', () {
    expect(failureFor('unreadable').retry, RetryAction.retake);
    expect(failureFor('not_an_image').retry, RetryAction.retake);
    expect(failureFor('session_expired').retry, isNull);
    expect(failureFor('session_completed').title, Copy.errExpiredTitle);
    expect(failureFor('insufficient_balance').title, Copy.errUnavailableTitle);
    expect(failureFor('network').retry, RetryAction.send);
    expect(failureFor('camera_denied').retry, RetryAction.camera);
    expect(failureFor('rate_limited').title, Copy.errFailedTitle);
    expect(failureFor('business_verification_required').title,
        Copy.errUnavailableTitle);
    expect(failureFor('insecure_api_url').retry, isNull);
  });

  test('a service still busy after the waits keeps the photos for another try',
      () {
    final f = failureFor('service_busy');
    expect(f.text, Copy.errBusy);
    expect(f.retry, RetryAction.send);
  });

  test('the wrong side reads differently for each side', () {
    expect(precheckMessage(PrecheckAnswer.wrongSide, Side.front),
        Copy.pcWrongFront);
    expect(
        precheckMessage(PrecheckAnswer.wrongSide, Side.back), Copy.pcWrongBack);
    expect(precheckMessage(PrecheckAnswer.glare, Side.front), Copy.pcGlare);
    expect(precheckMessage(PrecheckAnswer.ok, Side.front), isNull);
  });

  test('French and English both say something', () {
    for (final code in [
      'unreadable',
      'session_expired',
      'insufficient_balance',
      'service_busy',
      'network',
      'camera_denied',
      'capture_failed',
      'file_unreadable',
      'whatever',
    ]) {
      final f = failureFor(code);
      for (final lang in Lang.values) {
        expect(f.title.of(lang), isNotEmpty);
        expect(f.text.of(lang), isNotEmpty);
      }
    }
  });

  test('every line of the copy exists in both languages', () {
    for (final c in Copy.values) {
      expect(c.fr.trim(), isNotEmpty, reason: c.name);
      expect(c.en.trim(), isNotEmpty, reason: c.name);
    }
  });
}
