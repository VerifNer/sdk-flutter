import 'package:flutter_test/flutter_test.dart';
import 'package:verifner_flutter/src/core/retry.dart';

void main() {
  test('a 4xx is final: the person must act', () {
    expect(nextStep(422, 1), const Stop());
    expect(nextStep(402, 1), const Stop());
  });

  test('a dropped connection or a 5xx is retried with a doubling wait', () {
    expect(nextStep(null, 1),
        const RetryAfter(RetryReason.network, Duration(seconds: 1)));
    expect(nextStep(500, 2),
        const RetryAfter(RetryReason.network, Duration(seconds: 2)));
    expect(nextStep(502, 3), const Stop());
  });

  test('a 503 busy is waited out for about 30 s, with jitter', () {
    expect(nextStep(503, 1, random: () => 0),
        const RetryAfter(RetryReason.busy, Duration(seconds: 4)));
    expect(nextStep(503, 1, random: () => 1),
        const RetryAfter(RetryReason.busy, Duration(seconds: 6)));
    // Five waits of about 5 s between six tries.
    expect(nextStep(503, busyAttempts - 1), isA<RetryAfter>());
    expect(nextStep(503, busyAttempts), const Stop());
  });

  test('the limits and delays can be changed', () {
    expect(nextStep(null, 1, maxNetworkAttempts: 1), const Stop());
    expect(
        nextStep(null, 2, firstNetworkDelay: const Duration(milliseconds: 10)),
        const RetryAfter(RetryReason.network, Duration(milliseconds: 20)));
    expect(nextStep(503, 2, maxBusyAttempts: 2), const Stop());
  });
}
