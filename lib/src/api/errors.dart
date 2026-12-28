/// What the client throws. `code` is what the flow's `onError` reports.
sealed class VerifNerException implements Exception {
  const VerifNerException(this.code, this.message);

  /// E.g. `network`, `session_expired`, or `http_<status>`.
  final String code;

  /// For logs, in English.
  final String message;

  @override
  String toString() => '$runtimeType($code): $message';
}

/// The API could not be reached, after every retry.
final class VerifNerNetworkException extends VerifNerException {
  /// The API could not be reached.
  const VerifNerNetworkException([String message = 'network'])
      : super('network', message);

  /// Nothing moved for too long, or a try ran past its cap.
  bool get timedOut => message == 'timeout';
}

/// The API answered with an error.
final class VerifNerApiException extends VerifNerException {
  /// The API answered with an error.
  const VerifNerApiException(super.code, this.status, super.message);

  /// The HTTP status; 0 when nothing was sent.
  final int status;
}

/// The upload was stopped through its `abortTrigger`.
final class VerifNerAbortedException extends VerifNerException {
  /// The upload was stopped.
  const VerifNerAbortedException() : super('aborted', 'The upload was aborted');
}
