// The client-token calls, usable without the UI. The app never holds a
// secret: its server opened the session with the secret key and passed the
// app `{ id, client_token }` (15 minutes, single use).
//
//   final vn = VerifNerClient(apiUrl: …, sessionId: …, clientToken: …);
//   final s = await vn.session();                     // mode, status, branding
//   final r = await vn.verify(UploadFiles(front: …));  // 201 → result
//
// Same behaviour as @verifner/web and the React Native SDK: uploads retry on
// 5xx and dropped connections, wait out a busy service (503) for about 30 s
// (a 4xx is final, the person must act), and the photo check is advice that
// answers null on any failure.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart' show MediaType;
import 'package:meta/meta.dart';

import '../core/liveness.dart';
import '../core/retry.dart';
import '../nfc/chip_data.dart';
import '../nfc/mrz_key.dart';
import 'errors.dart';
import 'types.dart';

/// The API gives its MRZ reader a few seconds; past this the person types
/// the key.
const Duration mrzKeyTimeout = Duration(seconds: 10);

/// An upload that sends nothing for this long is given up.
const Duration uploadStall = Duration(seconds: 30);

/// One try never takes longer than this, however slowly it moves.
const Duration uploadMax = Duration(minutes: 5);

/// Past this the person has likely decided anyway; the answer would only
/// distract.
const Duration precheckTimeout = Duration(seconds: 7);

/// Replaces the build mode in tests: true behaves as a debug build.
@visibleForTesting
bool? debugBuildOverride;

bool get _debugBuild => debugBuildOverride ?? kDebugMode;

/// Replaces [precheckTimeout] in tests.
@visibleForTesting
Duration? debugPrecheckTimeout;

/// Why [url] may not carry photos, or null when it may. Photos of a document
/// and a face, and the client token, never travel unencrypted: a release
/// build talks to the API over HTTPS only. A debug build may use `http://`,
/// for a local API on the computer or the network.
String? insecureApiUrl(String url, {required bool debug}) {
  final lower = url.toLowerCase();
  if (lower.startsWith('https://')) return null;
  if (debug && lower.startsWith('http://')) return null;
  return debug
      ? 'apiUrl must start with https:// or http://'
      : 'apiUrl must start with https:// in a release build';
}

/// What one upload sends.
final class UploadFiles {
  /// What one upload sends.
  const UploadFiles({
    required this.front,
    this.back,
    this.selfie,
    this.chip,
    this.liveness,
  });

  /// The side with the portrait, or a passport's data page.
  final ImageFile front;

  /// A card's other side.
  final ImageFile? back;

  /// The person's face.
  final ImageFile? selfie;

  /// The document's chip, read over NFC: sent as the `chip` field.
  final ChipData? chip;

  /// The head-turn challenge after the selfie and the frames taken
  /// meanwhile: sent as the `liveness` field when there is a selfie and at
  /// least [minFrames] frames, so the API adds its liveness check.
  final LivenessBurst? liveness;
}

/// How an upload behaves. Every field has a default that suits a phone.
final class UploadOptions {
  /// How an upload behaves.
  const UploadOptions({
    this.onProgress,
    this.onRetry,
    this.attempts,
    this.busyAttempts,
    this.stallTimeout,
    this.responseTimeout,
    this.maxUploadTime,
    this.retryDelay,
    this.busyWait,
    this.abortTrigger,
  });

  /// The share sent, 0 to 1.
  final void Function(double fraction)? onProgress;

  /// Before each new try: [RetryReason.busy] while the service answers 503,
  /// [RetryReason.network] otherwise.
  final void Function(int attempt, RetryReason reason)? onRetry;

  /// Total tries on 5xx other than 503 and network failures (default 3).
  final int? attempts;

  /// Total tries while the service answers 503 busy (default 6, about 30 s).
  final int? busyAttempts;

  /// How long the upload may send nothing before it is given up (default
  /// 30 s). A slow upload that keeps moving is never cut.
  final Duration? stallTimeout;

  /// Once everything is sent, how long to wait for the answer. Default none:
  /// "sent" means handed to the phone's network stack, which on a slow link
  /// may hold much of the upload for a while yet, so only [maxUploadTime]
  /// applies.
  final Duration? responseTimeout;

  /// The most one try may take, sending and answer together (default 5 min).
  final Duration? maxUploadTime;

  /// First wait after a network failure, doubled each time (default 1 s).
  final Duration? retryDelay;

  /// Wait after a 503, give or take 20 % (default 5 s).
  final Duration? busyWait;

  /// Completing it stops the upload and any retry still to come: `verify`
  /// then throws [VerifNerAbortedException]. The flow aborts when it closes.
  final Future<void>? abortTrigger;
}

/// How an upload ended.
sealed class VerifyOutcome {
  const VerifyOutcome();
}

/// The photos went through.
final class VerifySent extends VerifyOutcome {
  /// The photos went through.
  const VerifySent(this.result);

  /// Null when the photos went through but the answer was lost: a try failed
  /// on the network, and the next one found the session already completed.
  /// Your server has the verdict (webhook, `GET /v1/sessions/:id`).
  final VerificationResult? result;
}

/// The API refused the upload, or could not take it.
final class VerifyFailed extends VerifyOutcome {
  /// The API refused the upload.
  const VerifyFailed(this.status, this.error);

  /// The HTTP status; 0 when nothing was sent.
  final int status;

  /// What the API said.
  final ApiError error;
}

/// The three client-token routes of one session, and the chip key.
class VerifNerClient {
  /// [apiUrl] is the API's origin, e.g. `https://api.verifner.com`. A
  /// release build accepts `https://` only; `http://` works in debug builds,
  /// for a local API. Pass [httpClient] to use your own (it is then yours to
  /// close); otherwise call [close] when done.
  VerifNerClient({
    required String apiUrl,
    required this.sessionId,
    required String clientToken,
    http.Client? httpClient,
  })  : _api = apiUrl.replaceFirst(RegExp(r'/$'), ''),
        _auth = 'Bearer $clientToken',
        _http = httpClient ?? http.Client(),
        _ownsClient = httpClient == null {
    _refused = insecureApiUrl(_api, debug: _debugBuild);
  }

  /// The session's id (`ses_…`).
  final String sessionId;

  final String _api;
  final String _auth;
  final http.Client _http;
  final bool _ownsClient;
  late final String? _refused;

  String get _base => '$_api/v1/sessions/${Uri.encodeComponent(sessionId)}';

  static final MediaType _jpeg = MediaType('image', 'jpeg');

  /// Frees the connection pool when the client made its own.
  void close() {
    if (_ownsClient) _http.close();
  }

  /// `GET /v1/sessions/:id/client`: mode, status, document asked, branding.
  /// Throws [VerifNerApiException] when the API refuses (`session_expired`,
  /// `unauthorized`…) and [VerifNerNetworkException] when it cannot be
  /// reached.
  Future<ClientSession> session() async {
    final refused = _refused;
    if (refused != null) {
      throw VerifNerApiException('insecure_api_url', 0, refused);
    }
    final http.Response r;
    try {
      r = await _http.get(
        Uri.parse('$_base/client'),
        headers: {'authorization': _auth},
      );
    } catch (_) {
      throw const VerifNerNetworkException();
    }
    final body = _decode(r.body);
    if (r.statusCode < 200 || r.statusCode >= 300) {
      final e = _errorOf(body);
      throw VerifNerApiException(
        e?.code ?? 'http_${r.statusCode}',
        r.statusCode,
        e?.message ?? 'HTTP ${r.statusCode}',
      );
    }
    if (body is! Map<String, Object?>) {
      throw VerifNerApiException(
          'http_${r.statusCode}', r.statusCode, 'Unexpected answer');
    }
    return ClientSession.fromJson(body);
  }

  /// The photo check: what a quick look at [image] saw, [PrecheckAnswer.ok],
  /// or null on any failure. Advice only, never stored or billed. Calls
  /// [onTimeout] when it gave up after [precheckTimeout]: the link is slow.
  Future<PrecheckAnswer?> precheck(
    ImageFile image,
    DocumentType document,
    Side side, {
    void Function()? onTimeout,
  }) async {
    if (_refused != null) return null;
    final stop = Completer<void>();
    try {
      final req = http.AbortableMultipartRequest(
        'POST',
        Uri.parse('$_base/precheck').replace(
          queryParameters: {'document': document.wire, 'side': side.name},
        ),
        abortTrigger: stop.future,
      )..headers['authorization'] = _auth;
      req.files.add(await http.MultipartFile.fromPath('image', image.path,
          filename: '${side.name}.jpg', contentType: _jpeg));
      final r =
          await _send(req).timeout(debugPrecheckTimeout ?? precheckTimeout);
      if (r.statusCode != 200) return null;
      final body = _decode(r.body);
      if (body is! Map<String, Object?> || body['checked'] != true) {
        return null;
      }
      final issue = body['issue'];
      if (issue == null) return PrecheckAnswer.ok;
      for (final a in PrecheckAnswer.values) {
        if (a.wire != null && a.wire == issue) return a;
      }
      return null;
    } on TimeoutException {
      onTimeout?.call();
      return null;
    } catch (_) {
      return null;
    } finally {
      if (!stop.isCompleted) stop.complete();
    }
  }

  /// The chip access key read by the API from the photo that shows the MRZ
  /// (the passport data page, the back of a card). Null when it could not be
  /// read with certainty, or on any failure: ask the person instead.
  Future<MrzKey?> mrzKey(ImageFile image) async {
    if (_refused != null) return null;
    final stop = Completer<void>();
    try {
      final req = http.AbortableMultipartRequest(
        'POST',
        Uri.parse('$_base/mrz'),
        abortTrigger: stop.future,
      )..headers['authorization'] = _auth;
      req.files.add(await http.MultipartFile.fromPath('image', image.path,
          filename: 'document.jpg', contentType: _jpeg));
      final r = await _send(req).timeout(mrzKeyTimeout);
      if (r.statusCode != 200) return null;
      final body = _decode(r.body);
      if (body is! Map<String, Object?>) return null;
      final k = body['key'];
      if (k is! Map<String, Object?>) return null;
      return MrzKey(
        documentNumber: '${k['document_number']}',
        dateOfBirth: '${k['date_of_birth']}',
        dateOfExpiry: '${k['date_of_expiry']}',
      );
    } catch (_) {
      return null;
    } finally {
      if (!stop.isCompleted) stop.complete();
    }
  }

  /// `POST /v1/sessions/:id/verify`: sends the photos, retrying as described
  /// at the top of this file. Throws [VerifNerNetworkException] when nothing
  /// got through, and [VerifNerAbortedException] when
  /// [UploadOptions.abortTrigger] completes.
  Future<VerifyOutcome> verify(
    UploadFiles files, {
    UploadOptions options = const UploadOptions(),
  }) async {
    final refused = _refused;
    if (refused != null) {
      return VerifyFailed(0, ApiError('insecure_api_url', refused));
    }
    for (final f in [files.front, files.back, files.selfie]) {
      if (f != null && !await File(f.path).exists()) {
        return const VerifyFailed(
            0, ApiError('file_unreadable', 'A photo file is missing'));
      }
    }
    final abort = _Abort(options.abortTrigger);
    _Answer? last;
    VerifNerNetworkException? lastError;
    // A try that ended without a clear answer (dropped, timed out, a 5xx
    // other than busy) may still have reached the API.
    var uncertain = false;
    for (var i = 1;; i++) {
      try {
        last = await _once(files, options, abort);
      } on VerifNerAbortedException {
        rethrow;
      } catch (e) {
        if (abort.aborted) throw const VerifNerAbortedException();
        last = null;
        lastError = e is VerifNerNetworkException
            ? e
            : const VerifNerNetworkException();
      }
      final step = nextStep(
        last?.status,
        i,
        maxNetworkAttempts: options.attempts,
        maxBusyAttempts: options.busyAttempts,
        firstNetworkDelay: options.retryDelay,
        busyDelay: options.busyWait,
      );
      if (step is! RetryAfter) break;
      if (step.reason == RetryReason.network) uncertain = true;
      options.onRetry?.call(i, step.reason);
      await abort.wait(step.wait);
      if (abort.aborted) throw const VerifNerAbortedException();
    }
    if (last == null) throw lastError ?? const VerifNerNetworkException();
    if (last.status == 201 || last.status == 200) {
      final body = last.body;
      return VerifySent(body is Map<String, Object?>
          ? VerificationResult.fromJson(body)
          : null);
    }
    final err = _errorOf(last.body);
    // The earlier try went through and only its answer was lost: the photos
    // are in, which is what the person needs to hear.
    if (uncertain && last.status == 409 && err?.code == 'session_completed') {
      return const VerifySent(null);
    }
    return VerifyFailed(
      last.status,
      ApiError(
        err?.code ?? 'http_${last.status}',
        err?.message ?? 'HTTP ${last.status}',
      ),
    );
  }

  Future<_Answer> _once(
    UploadFiles files,
    UploadOptions u,
    _Abort abort,
  ) async {
    if (abort.aborted) throw const VerifNerAbortedException();
    final uri = Uri.parse('$_base/verify');
    final form = http.MultipartRequest('POST', uri);
    for (final (name, f) in [
      ('front', files.front),
      ('back', files.back),
      ('selfie', files.selfie),
    ]) {
      if (f == null) continue;
      form.files.add(await http.MultipartFile.fromPath(name, f.path,
          filename: '$name.jpg', contentType: _jpeg));
    }
    final chip = files.chip;
    if (chip != null) form.fields['chip'] = jsonEncode(chip.toJson());
    final liveness = files.liveness;
    if (files.selfie != null &&
        liveness != null &&
        liveness.frames.length >= minFrames) {
      form.fields['liveness'] = jsonEncode(liveness.toJson());
    }
    if (abort.aborted) throw const VerifNerAbortedException();

    // No fixed total: on a slow link a whole upload can take minutes and
    // still be fine. Give up when nothing has been sent for `stall`, or past
    // `max`. Once everything is sent, only `max` counts (or
    // `responseTimeout` when given): the bytes may still sit in the phone's
    // buffers, and giving up then sends them all again.
    final total = form.contentLength;
    final stall = u.stallTimeout ?? uploadStall;
    final done = Completer<_Answer>();
    final stop = Completer<void>();
    Timer? timer;
    late final Timer cap;

    void settle(void Function() then) {
      if (done.isCompleted) return;
      timer?.cancel();
      cap.cancel();
      then();
    }

    void halt(Object error) => settle(() {
          if (!stop.isCompleted) stop.complete();
          done.completeError(error);
        });

    void arm(Duration? d) {
      if (done.isCompleted) return;
      timer?.cancel();
      timer = d == null
          ? null
          : Timer(d, () => halt(const VerifNerNetworkException('timeout')));
    }

    cap = Timer(u.maxUploadTime ?? uploadMax,
        () => halt(const VerifNerNetworkException('timeout')));
    arm(stall);
    abort.onAbort(() => halt(const VerifNerAbortedException()));

    final req = _UploadRequest(
      uri,
      _metered(form.finalize(), (sent) {
        if (total > 0) u.onProgress?.call(math.min(1, sent / total));
        arm(sent >= total ? u.responseTimeout : stall);
      }),
      stop.future,
    )
      ..headers.addAll(form.headers)
      ..headers['authorization'] = _auth
      ..contentLength = total;

    unawaited(() async {
      try {
        final r = await _send(req);
        settle(() => done.complete(_Answer(r.statusCode, _decode(r.body))));
      } catch (_) {
        halt(const VerifNerNetworkException());
      }
    }());
    return done.future;
  }

  Future<http.Response> _send(http.BaseRequest req) async =>
      http.Response.fromStream(await _http.send(req));
}

/// The body as the server's network stack takes it: in pieces of at most
/// 64 KB, counted as each one is taken, so a stalled connection shows.
Stream<List<int>> _metered(
  Stream<List<int>> source,
  void Function(int sent) onSent,
) async* {
  const piece = 64 * 1024;
  var sent = 0;
  await for (final chunk in source) {
    final bytes = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
    for (var o = 0; o < bytes.length; o += piece) {
      final part =
          Uint8List.sublistView(bytes, o, math.min(o + piece, bytes.length));
      yield part;
      sent += part.length;
      onSent(sent);
    }
  }
}

final class _UploadRequest extends http.BaseRequest with http.Abortable {
  _UploadRequest(Uri url, this._body, this.abortTrigger) : super('POST', url);

  final Stream<List<int>> _body;

  @override
  final Future<void>? abortTrigger;

  @override
  http.ByteStream finalize() {
    super.finalize();
    return http.ByteStream(_body);
  }
}

final class _Answer {
  const _Answer(this.status, this.body);
  final int status;
  final Object? body;
}

/// Follows an upload's `abortTrigger` across its tries and waits.
final class _Abort {
  _Abort(Future<void>? trigger) {
    trigger?.then((_) {
      aborted = true;
      for (final f in List.of(_listeners)) {
        f();
      }
      _listeners.clear();
    });
  }

  bool aborted = false;
  final List<void Function()> _listeners = [];

  void onAbort(void Function() f) {
    if (aborted) {
      f();
    } else {
      _listeners.add(f);
    }
  }

  /// Waits [d], or less if the upload is aborted meanwhile.
  Future<void> wait(Duration d) {
    if (aborted) return Future.value();
    final c = Completer<void>();
    final t = Timer(d, () {
      if (!c.isCompleted) c.complete();
    });
    onAbort(() {
      t.cancel();
      if (!c.isCompleted) c.complete();
    });
    return c.future;
  }
}

Object? _decode(String body) {
  if (body.isEmpty) return null;
  try {
    return jsonDecode(body);
  } catch (_) {
    return null;
  }
}

ApiError? _errorOf(Object? body) {
  if (body is! Map<String, Object?>) return null;
  final e = body['error'];
  if (e is! Map<String, Object?>) return null;
  final code = e['code'];
  if (code is! String) return null;
  final message = e['message'];
  return ApiError(code, message is String ? message : code);
}
