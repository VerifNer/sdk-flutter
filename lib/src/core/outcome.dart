// What the person sees for an error code and a photo-check issue. Same table
// as @verifner/web and the React Native SDK: every error says what to do
// next, and a 422 leaves the session usable so the person can retake the
// photos.
import '../api/types.dart';
import '../l10n/copy.dart';

/// What the retry button does.
enum RetryAction {
  /// Back to the document tips.
  retake,

  /// Upload the same photos again.
  send,

  /// The camera again.
  camera,

  /// The screen the person was on.
  page,

  /// Check the session again.
  session,
}

/// The error screen for a code.
final class Failure {
  /// The error screen for a code.
  const Failure(this.code, this.title, this.text, this.retry);

  /// The code `onError` reports.
  final String code;

  /// The screen's title.
  final Copy title;

  /// What to do next.
  final Copy text;

  /// What the retry button does; null when the person cannot fix it here.
  final RetryAction? retry;
}

/// The error screen for [code].
Failure failureFor(String code) {
  if (code == 'unreadable' ||
      code == 'not_an_image' ||
      code == 'extraction_failed') {
    return Failure(
        code, Copy.errUnreadableTitle, Copy.errUnreadable, RetryAction.retake);
  }
  // insecure_api_url: an http:// apiUrl in a release build, nothing was
  // sent.
  if (code.startsWith('session_') ||
      code == 'unauthorized' ||
      code == 'insecure_api_url') {
    return Failure(code, Copy.errExpiredTitle, Copy.errExpired, null);
  }
  // Still busy after about 30 s of waiting: the session is open, the photos
  // kept.
  if (code == 'service_busy') {
    return Failure(
        code, Copy.errUnavailableTitle, Copy.errBusy, RetryAction.send);
  }
  if (code == 'insufficient_balance' ||
      code == 'business_verification_required') {
    return Failure(
        code, Copy.errUnavailableTitle, Copy.errUnavailable, RetryAction.send);
  }
  if (code == 'network') {
    return Failure(
        code, Copy.errNetworkTitle, Copy.errNetwork, RetryAction.send);
  }
  if (code == 'camera_denied' || code == 'camera_unavailable') {
    return Failure(
        code, Copy.errCameraTitle, Copy.errCamera, RetryAction.camera);
  }
  if (code == 'capture_failed') {
    return Failure(
        code, Copy.errFailedTitle, Copy.errUnreadable, RetryAction.camera);
  }
  if (code == 'file_unreadable') {
    return Failure(code, Copy.errFileTitle, Copy.errFile, RetryAction.page);
  }
  return Failure(code, Copy.errFailedTitle, Copy.errNetwork, RetryAction.send);
}

/// The message for a photo-check issue; the wrong side reads differently
/// for each side. Null for [PrecheckAnswer.ok].
Copy? precheckMessage(PrecheckAnswer issue, Side side) => switch (issue) {
      PrecheckAnswer.ok => null,
      PrecheckAnswer.wrongSide =>
        side == Side.front ? Copy.pcWrongFront : Copy.pcWrongBack,
      PrecheckAnswer.notADocument => Copy.pcNotDocument,
      PrecheckAnswer.cutOff => Copy.pcCutOff,
      PrecheckAnswer.obstructed => Copy.pcObstructed,
      PrecheckAnswer.glare => Copy.pcGlare,
      PrecheckAnswer.illegible => Copy.pcIllegible,
    };
