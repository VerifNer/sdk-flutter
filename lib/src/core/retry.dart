// When an upload is tried again, as in @verifner/web and the React Native
// SDK: a 4xx is final (the person must act), a dropped connection or a 5xx is
// retried a few times, and a 503 (the service is busy, the session is still
// open) is waited out for about 30 s, since waiting is all there is to do.
import 'dart:math' as math;

/// Why an upload is tried again.
enum RetryReason {
  /// The connection dropped, or the API answered a 5xx other than 503.
  network,

  /// The API answered 503: busy, the session is still open.
  busy,
}

/// Tries after a dropped connection or a 5xx other than 503.
const int networkAttempts = 3;

/// Tries while the API answers 503 busy: about 30 s of waiting in all.
const int busyAttempts = 6;

/// The API's `Retry-After`.
const Duration busyWait = Duration(seconds: 5);

/// The first wait after a network failure, doubled each time.
const Duration networkDelay = Duration(seconds: 1);

/// What to do after a try.
sealed class RetryStep {
  const RetryStep();
}

/// Hand back the last answer.
final class Stop extends RetryStep {
  /// Hand back the last answer.
  const Stop();

  @override
  bool operator ==(Object other) => other is Stop;

  @override
  int get hashCode => 0;

  @override
  String toString() => 'Stop()';
}

/// Wait [wait], then try again.
final class RetryAfter extends RetryStep {
  /// Wait [wait], then try again.
  const RetryAfter(this.reason, this.wait);

  /// Why the try failed.
  final RetryReason reason;

  /// How long to wait before the next try.
  final Duration wait;

  @override
  bool operator ==(Object other) =>
      other is RetryAfter && other.reason == reason && other.wait == wait;

  @override
  int get hashCode => Object.hash(reason, wait);

  @override
  String toString() => 'RetryAfter($reason, $wait)';
}

final math.Random _random = math.Random();

/// What to do after try [attempt] (1-based) ended with [status], or null for
/// a network error: hand back the response, or wait and try again.
RetryStep nextStep(
  int? status,
  int attempt, {
  int? maxNetworkAttempts,
  int? maxBusyAttempts,
  Duration? firstNetworkDelay,
  Duration? busyDelay,
  double Function()? random,
}) {
  if (status != null && status < 500) return const Stop();
  if (status == 503) {
    if (attempt >= (maxBusyAttempts ?? busyAttempts)) return const Stop();
    // Spread the clients that were refused together, so they do not all
    // come back at once.
    final jitter = 0.8 + (random ?? _random.nextDouble)() * 0.4;
    return RetryAfter(RetryReason.busy, (busyDelay ?? busyWait) * jitter);
  }
  if (attempt >= (maxNetworkAttempts ?? networkAttempts)) return const Stop();
  return RetryAfter(
    RetryReason.network,
    (firstNetworkDelay ?? networkDelay) * math.pow(2, attempt - 1),
  );
}
