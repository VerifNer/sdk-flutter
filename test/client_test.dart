// The client's behaviour, kept in step with the React Native SDK's
// src/__tests__/client.test.ts.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:verifner_flutter/src/api/client.dart'
    show debugBuildOverride, debugPrecheckTimeout;
import 'package:verifner_flutter/verifner_flutter.dart';

import 'fake_http.dart';

const _result = {
  'id': 'vrf_abcdef',
  'verdict': 'verified',
  'score': 0.97,
  'document_type': 'cni',
  'latency_ms': 4200,
  'created_at': '2026-10-02T10:00:00.000Z',
};

const _busy = {
  'error': {'code': 'service_busy', 'message': 'busy'},
};

const _completed = {
  'error': {
    'code': 'session_completed',
    'message': 'This session already has a verification',
  },
};

/// Short delays so the timing tests run in well under a second.
const _quick = UploadOptions(
  stallTimeout: Duration(milliseconds: 60),
  responseTimeout: Duration(milliseconds: 80),
  maxUploadTime: Duration(seconds: 2),
  retryDelay: Duration(milliseconds: 1),
);

UploadOptions _with(
  UploadOptions o, {
  void Function(double)? onProgress,
  void Function(int, RetryReason)? onRetry,
  int? attempts,
  int? busyAttempts,
  Duration? busyWait,
  Duration? maxUploadTime,
  Duration? responseTimeout,
  Duration? retryDelay,
  Future<void>? abortTrigger,
  bool noResponseTimeout = false,
}) =>
    UploadOptions(
      onProgress: onProgress ?? o.onProgress,
      onRetry: onRetry ?? o.onRetry,
      attempts: attempts ?? o.attempts,
      busyAttempts: busyAttempts ?? o.busyAttempts,
      stallTimeout: o.stallTimeout,
      responseTimeout:
          noResponseTimeout ? null : responseTimeout ?? o.responseTimeout,
      maxUploadTime: maxUploadTime ?? o.maxUploadTime,
      retryDelay: retryDelay ?? o.retryDelay,
      busyWait: busyWait ?? o.busyWait,
      abortTrigger: abortTrigger ?? o.abortTrigger,
    );

late Directory _dir;
late ImageFile _front, _back, _selfie, _big;

VerifNerClient _client(http.Client h, {String? apiUrl}) => VerifNerClient(
      apiUrl: apiUrl ?? 'https://api.example.com/',
      sessionId: 'ses_abc',
      clientToken: 'vn_ct_tok',
      httpClient: h,
    );

/// Reads one 64 KB piece of the body every [every], then answers.
Drive _slowReader(Duration every, {http.StreamedResponse? answer}) =>
    Drive((r) async {
      await for (final c in r.body) {
        r.received.addAll(c);
        await Future<void>.delayed(every);
      }
      if (answer == null) return Completer<http.StreamedResponse>().future;
      await Future<void>.delayed(const Duration(milliseconds: 40));
      return answer;
    });

Future<void> _tick() => Future<void>.delayed(Duration.zero);

void main() {
  setUpAll(() async {
    _dir = await Directory.systemTemp.createTemp('verifner_test');
    Future<ImageFile> file(String name, int size) async {
      final f = File('${_dir.path}/$name');
      // Synthetic bytes: the client never looks inside.
      await f.writeAsBytes(List<int>.filled(size, 0x41));
      return ImageFile(f.path, width: 10, height: 10);
    }

    _front = await file('front.jpg', 200);
    _back = await file('back.jpg', 200);
    _selfie = await file('selfie.jpg', 200);
    // Five 64 KB pieces, for the timing tests.
    _big = await file('big.jpg', 5 * 64 * 1024 - 1000);
  });

  tearDownAll(() => _dir.delete(recursive: true));

  tearDown(() {
    debugBuildOverride = null;
    debugPrecheckTimeout = null;
  });

  test('session() reads the client view with the client token', () async {
    final h = FakeHttp([
      Reply(200, {
        'id': 'ses_abc',
        'mode': 'test',
        'status': 'pending',
        'document_type': null,
        'expires_at': '2026-10-02T10:15:00.000Z',
        'training': false,
        'branding': null,
      }),
    ]);
    final s = await _client(h).session();
    expect(s.mode, SessionMode.test);
    expect(s.status, SessionStatus.pending);
    expect(s.documentType, isNull);
    expect(h.sent.single.url,
        'https://api.example.com/v1/sessions/ses_abc/client');
    expect(h.sent.single.header('authorization'), 'Bearer vn_ct_tok');
  });

  test('session() reads branding and tolerates values it does not know',
      () async {
    final h = FakeHttp([
      Reply(200, {
        'id': 'ses_abc',
        'mode': 'live',
        'status': 'something_new',
        'document_type': 'passport',
        'expires_at': 'not a date',
        'training': true,
        'branding': {
          'color': '#0A7C66',
          'show_welcome': false,
          'texts': {'start': 'Go'},
          'unknown_key': 1,
        },
      }),
    ]);
    final s = await _client(h).session();
    expect(s.mode, SessionMode.live);
    expect(s.status, SessionStatus.unknown);
    expect(s.documentType, DocumentType.passport);
    expect(s.expiresAt, isNull);
    expect(s.training, isTrue);
    expect(s.branding?.color, '#0A7C66');
    expect(s.branding?.showWelcome, isFalse);
    expect(s.branding?.start, 'Go');
  });

  test(
      'session() surfaces the API error code, and a dropped connection as '
      'a network error', () async {
    final bad = FakeHttp([
      Reply(401, {
        'error': {
          'code': 'unauthorized',
          'message': 'Unknown session or bad client token',
        },
      }),
    ]);
    await expectLater(
      _client(bad).session(),
      throwsA(isA<VerifNerApiException>()
          .having((e) => e.code, 'code', 'unauthorized')
          .having((e) => e.status, 'status', 401)),
    );
    await expectLater(_client(FakeHttp([Drop()])).session(),
        throwsA(isA<VerifNerNetworkException>()));
  });

  test('precheck() maps the answer: ok, an issue, or null for anything else',
      () async {
    Future<PrecheckAnswer?> answer(Step s) =>
        _client(FakeHttp([s])).precheck(_front, DocumentType.cni, Side.front);
    expect(await answer(Reply(200, {'issue': null, 'checked': true})),
        PrecheckAnswer.ok);
    expect(await answer(Reply(200, {'issue': 'wrong_side', 'checked': true})),
        PrecheckAnswer.wrongSide);
    expect(await answer(Reply(200, {'issue': null, 'checked': false})), null);
    expect(
        await answer(Reply(200, {'issue': 'something_new', 'checked': true})),
        null);
    expect(
        await answer(Reply(429, {
          'error': {'code': 'rate_limited'},
        })),
        null);
    expect(await answer(Drop()), null);
  });

  test('precheck() names the document and side in the query', () async {
    final h = FakeHttp([
      Reply(200, {'issue': null, 'checked': true}),
    ]);
    await _client(h).precheck(_back, DocumentType.cniOld, Side.back);
    expect(
      h.sent.single.url,
      'https://api.example.com/v1/sessions/ses_abc/precheck'
      '?document=cni_old&side=back',
    );
    expect(h.sent.single.fields, ['image']);
  });

  test('precheck() says when it gave up on a slow link', () async {
    debugPrecheckTimeout = const Duration(milliseconds: 50);
    var timedOut = 0;
    final stalled =
        FakeHttp([Drive((_) => Completer<http.StreamedResponse>().future)]);
    expect(
      await _client(stalled).precheck(_front, DocumentType.cni, Side.front,
          onTimeout: () => timedOut++),
      null,
    );
    expect(timedOut, 1);
    await _tick();
    expect(stalled.sent.single.aborted, isTrue);
    // Any other failure is not a slow link.
    expect(
      await _client(FakeHttp([Drop()])).precheck(
          _front, DocumentType.cni, Side.front,
          onTimeout: () => timedOut++),
      null,
    );
    expect(timedOut, 1);
  });

  test('verify() uploads front, back and selfie and returns the result on 201',
      () async {
    final h = FakeHttp([Reply(201, _result)]);
    final progress = <double>[];
    final out = await _client(h).verify(
      UploadFiles(front: _front, back: _back, selfie: _selfie),
      options: UploadOptions(onProgress: progress.add),
    );
    expect(out, isA<VerifySent>());
    final r = (out as VerifySent).result!;
    expect(r.id, 'vrf_abcdef');
    expect(r.verdict, Verdict.verified);
    expect(r.score, 0.97);
    expect(r.latency, const Duration(milliseconds: 4200));
    expect(progress.last, 1);
    for (var i = 1; i < progress.length; i++) {
      expect(progress[i], greaterThanOrEqualTo(progress[i - 1]));
    }
    final sent = h.sent.single;
    expect(sent.url, 'https://api.example.com/v1/sessions/ses_abc/verify');
    expect(sent.header('authorization'), 'Bearer vn_ct_tok');
    expect(sent.fields, ['front', 'back', 'selfie']);
    expect(sent.header('content-type'), startsWith('multipart/form-data'));
  });

  test('verify() retries 5xx and dropped connections, then succeeds', () async {
    final h = FakeHttp([Reply(502), Drop(), Reply(201, _result)]);
    final retries = <int>[];
    final out = await _client(h).verify(
      UploadFiles(front: _front),
      options: UploadOptions(
        retryDelay: const Duration(milliseconds: 1),
        onRetry: (n, _) => retries.add(n),
      ),
    );
    expect(out, isA<VerifySent>());
    expect(retries, [1, 2]);
    expect(h.sent.first.fields, ['front']);
  });

  test(
      'verify() sends the liveness burst with a selfie and at least three '
      'frames', () async {
    final h = FakeHttp(
        [Reply(201, _result), Reply(201, _result), Reply(201, _result)]);
    final c = _client(h);
    const challenge = [Direction.left, Direction.right];
    await c.verify(UploadFiles(
      front: _front,
      selfie: _selfie,
      liveness:
          const LivenessBurst(challenge: challenge, frames: ['a', 'b', 'c']),
    ));
    expect(h.sent[0].fields, ['liveness', 'front', 'selfie']);
    expect(jsonDecode(h.sent[0].field('liveness')!), {
      'challenge': ['left', 'right'],
      'frames': ['a', 'b', 'c'],
    });
    // Too few frames, or no selfie to measure them against: left out.
    await c.verify(UploadFiles(
      front: _front,
      selfie: _selfie,
      liveness: const LivenessBurst(challenge: challenge, frames: ['a', 'b']),
    ));
    expect(h.sent[1].fields, ['front', 'selfie']);
    await c.verify(UploadFiles(
      front: _front,
      liveness:
          const LivenessBurst(challenge: challenge, frames: ['a', 'b', 'c']),
    ));
    expect(h.sent[2].fields, ['front']);
  });

  test('verify() waits out a busy service (503) and says so', () async {
    final h =
        FakeHttp([Reply(503, _busy), Reply(503, _busy), Reply(201, _result)]);
    final retries = <String>[];
    final out = await _client(h).verify(
      UploadFiles(front: _front),
      options: UploadOptions(
        busyWait: const Duration(milliseconds: 1),
        onRetry: (n, why) => retries.add('$n:${why.name}'),
      ),
    );
    expect(out, isA<VerifySent>());
    expect(retries, ['1:busy', '2:busy']);
  });

  test('verify() never retries a 4xx: the person must act', () async {
    final h = FakeHttp([
      Reply(422, {
        'error': {'code': 'unreadable', 'message': 'front image too blurred'},
      }),
    ]);
    final out = await _client(h).verify(UploadFiles(front: _front),
        options: const UploadOptions(retryDelay: Duration(milliseconds: 1)));
    expect(out, isA<VerifyFailed>());
    final f = out as VerifyFailed;
    expect(f.status, 422);
    expect(f.error.code, 'unreadable');
    expect(f.error.message, 'front image too blurred');
    expect(h.sent, hasLength(1));
  });

  test(
      'verify() reports the last 5xx, or a network error when nothing got '
      'through', () async {
    final fivexx = FakeHttp([
      Reply(500),
      Reply(503, {
        'error': {'code': 'internal', 'message': 'down'},
      }),
    ]);
    final out = await _client(fivexx).verify(
      UploadFiles(front: _front),
      options: const UploadOptions(
        retryDelay: Duration(milliseconds: 1),
        attempts: 2,
        busyAttempts: 2,
        busyWait: Duration(milliseconds: 1),
      ),
    );
    expect((out as VerifyFailed).status, 503);
    expect(out.error.code, 'internal');
    final offline = FakeHttp([Drop(), Drop(), Drop()]);
    await expectLater(
      _client(offline).verify(UploadFiles(front: _front),
          options: const UploadOptions(retryDelay: Duration(milliseconds: 1))),
      throwsA(isA<VerifNerNetworkException>()),
    );
    expect(offline.sent, hasLength(3));
  });

  test(
      'a session that already has a verification answers 409 '
      'session_completed', () async {
    final out = await _client(FakeHttp([Reply(409, _completed)]))
        .verify(UploadFiles(front: _front));
    expect((out as VerifyFailed).error.code, 'session_completed');
  });

  test('verify() sends the chip as one JSON field next to the photos',
      () async {
    final h = FakeHttp([Reply(201, _result)]);
    await _client(h).verify(UploadFiles(
      front: _front,
      chip: const ChipData(
        sod: 'AQID',
        dg1: 'BAU=',
        dg2: 'Bg==',
        accessProtocol: AccessProtocol.pace,
      ),
    ));
    expect(h.sent.single.fields.toSet(), {'chip', 'front'});
    expect(jsonDecode(h.sent.single.field('chip')!),
        {'sod': 'AQID', 'dg1': 'BAU=', 'dg2': 'Bg=='});
  });

  test('verify() refuses a missing photo file without sending anything',
      () async {
    final h = FakeHttp([]);
    final out = await _client(h).verify(UploadFiles(
        front: _front, back: ImageFile('${_dir.path}/nothing-here.jpg')));
    expect((out as VerifyFailed).error.code, 'file_unreadable');
    expect(out.status, 0);
    expect(h.sent, isEmpty);
  });

  test(
      'mrzKey() asks the API for the chip key and answers null on anything '
      'else', () async {
    Future<MrzKey?> answer(Step s, [FakeHttp? into]) =>
        _client(into ?? FakeHttp([s])).mrzKey(_back);
    final h = FakeHttp([
      Reply(200, {
        'key': {
          'document_number': 'L898902C3',
          'date_of_birth': '740812',
          'date_of_expiry': '120415',
        },
      }),
    ]);
    expect(
      await answer(Drop(), h),
      MrzKey(
          documentNumber: 'L898902C3',
          dateOfBirth: '740812',
          dateOfExpiry: '120415'),
    );
    expect(
        h.sent.single.url, 'https://api.example.com/v1/sessions/ses_abc/mrz');
    expect(h.sent.single.request.method, 'POST');
    expect(await answer(Reply(200, {'key': null})), null);
    expect(
        await answer(Reply(404, {
          'error': {'code': 'not_found'},
        })),
        null);
    expect(await answer(Drop()), null);
    // A key that is not in MRZ form is not passed on.
    expect(
      await answer(Reply(200, {
        'key': {
          'document_number': 'x',
          'date_of_birth': '1974',
          'date_of_expiry': '',
        },
      })),
      null,
    );
  });

  test('verify() lets a slow upload finish as long as it keeps moving',
      () async {
    // Five pieces 40 ms apart: 200 ms in all, three times the stall delay.
    final h = FakeHttp([
      _slowReader(const Duration(milliseconds: 40),
          answer: reply(201, _result)),
    ]);
    final out = await _client(h)
        .verify(UploadFiles(front: _big), options: _with(_quick, attempts: 1));
    expect(out, isA<VerifySent>());
  });

  test('verify() gives up on an upload that stops sending', () async {
    final h = FakeHttp([
      Drive((r) {
        // Takes one piece, then nothing more.
        // Left paused on purpose: the upload must notice it stalls.
        // ignore: cancel_subscriptions
        late StreamSubscription<List<int>> sub;
        sub = r.body.listen((c) {
          r.received.addAll(c);
          sub.pause();
        });
        return Completer<http.StreamedResponse>().future;
      }),
    ]);
    final watch = Stopwatch()..start();
    await expectLater(
      _client(h).verify(UploadFiles(front: _big),
          options: _with(_quick, attempts: 1)),
      throwsA(isA<VerifNerNetworkException>()
          .having((e) => e.timedOut, 'timedOut', isTrue)),
    );
    expect(watch.elapsedMilliseconds, lessThan(1000),
        reason: 'the stall delay, not the cap');
    await _tick();
    expect(h.sent.single.aborted, isTrue);
  });

  test('verify() waits for the answer once everything is sent, then gives up',
      () async {
    final h = FakeHttp([
      Drive((r) async {
        await r.drain();
        return Completer<http.StreamedResponse>().future;
      }),
    ]);
    final watch = Stopwatch()..start();
    await expectLater(
      _client(h).verify(UploadFiles(front: _big),
          options: _with(_quick, attempts: 1)),
      throwsA(isA<VerifNerNetworkException>()),
    );
    expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(75),
        reason: 'the answer delay, longer than the stall');
  });

  test('verify() never lets one try run past its cap', () async {
    // Keeps moving (a piece every 40 ms, under the 60 ms stall), but the
    // whole body would take 200 ms against a 120 ms cap.
    final h = FakeHttp([_slowReader(const Duration(milliseconds: 40))]);
    final watch = Stopwatch()..start();
    await expectLater(
      _client(h).verify(UploadFiles(front: _big),
          options: _with(_quick,
              maxUploadTime: const Duration(milliseconds: 120), attempts: 1)),
      throwsA(isA<VerifNerNetworkException>()),
    );
    expect(watch.elapsedMilliseconds, lessThan(190));
  });

  test(
      'verify() keeps waiting once everything is sent: "sent" may only mean '
      'buffered', () async {
    // Everything is taken at once, and the answer comes 300 ms later, five
    // times the stall delay: only the cap may end the try.
    final h = FakeHttp([
      Drive((r) async {
        await r.drain();
        await Future<void>.delayed(const Duration(milliseconds: 300));
        return reply(201, _result);
      }),
    ]);
    final out = await _client(h).verify(UploadFiles(front: _big),
        options: _with(_quick, attempts: 1, noResponseTimeout: true));
    expect(out, isA<VerifySent>());
  });

  test('verify() takes "session completed" after a lost answer as sent',
      () async {
    final lost = await _client(FakeHttp([Drop(), Reply(409, _completed)]))
        .verify(UploadFiles(front: _front), options: _quick);
    expect(lost, isA<VerifySent>());
    expect((lost as VerifySent).result, isNull);
    // On a first try it is a real error: the session was used elsewhere.
    final first = await _client(FakeHttp([Reply(409, _completed)]))
        .verify(UploadFiles(front: _front), options: _quick);
    expect(first, isA<VerifyFailed>());
    // After a busy 503 nothing was recorded, so it stays an error too.
    final afterBusy =
        await _client(FakeHttp([Reply(503, _busy), Reply(409, _completed)]))
            .verify(UploadFiles(front: _front),
                options:
                    _with(_quick, busyWait: const Duration(milliseconds: 1)));
    expect(afterBusy, isA<VerifyFailed>());
  });

  test('verify() stops a running upload when aborted, and tries no more',
      () async {
    final h =
        FakeHttp([Drive((_) => Completer<http.StreamedResponse>().future)]);
    final abort = Completer<void>();
    final out = _client(h).verify(UploadFiles(front: _front),
        options: UploadOptions(abortTrigger: abort.future));
    while (h.sent.isEmpty) {
      await _tick();
    }
    abort.complete();
    await expectLater(out, throwsA(isA<VerifNerAbortedException>()));
    await _tick();
    expect(h.sent.single.aborted, isTrue);
  });

  test(
      'verify() gives up between retries when aborted, and sends nothing '
      'once aborted', () async {
    final h = FakeHttp([Drop(), Reply(201, _result)]);
    final abort = Completer<void>();
    await expectLater(
      _client(h).verify(
        UploadFiles(front: _front),
        options: UploadOptions(
          abortTrigger: abort.future,
          retryDelay: const Duration(seconds: 10),
          onRetry: (_, __) => abort.complete(),
        ),
      ),
      throwsA(isA<VerifNerAbortedException>()),
    );
    expect(h.sent, hasLength(1), reason: 'no second try');
    final none = FakeHttp([]);
    await expectLater(
      _client(none).verify(UploadFiles(front: _front),
          options: UploadOptions(abortTrigger: abort.future)),
      throwsA(isA<VerifNerAbortedException>()),
    );
    expect(none.sent, isEmpty);
  });

  test('a release build sends nothing to an http:// API', () async {
    debugBuildOverride = false;
    final h = FakeHttp([]);
    final c = _client(h, apiUrl: 'http://api.example.com');
    await expectLater(
      c.session(),
      throwsA(isA<VerifNerApiException>()
          .having((e) => e.code, 'code', 'insecure_api_url')),
    );
    final out = await c.verify(UploadFiles(front: _front));
    expect((out as VerifyFailed).error.code, 'insecure_api_url');
    expect(await c.precheck(_front, DocumentType.cni, Side.front), null);
    expect(await c.mrzKey(_front), null);
    expect(h.sent, isEmpty);
  });

  test('a debug build may use http://, for a local API', () async {
    debugBuildOverride = true;
    final h = FakeHttp([
      Reply(200, {'id': 'ses_abc', 'mode': 'test', 'status': 'pending'}),
    ]);
    await _client(h, apiUrl: 'http://192.168.1.20:8090').session();
    expect(h.sent.single.url,
        'http://192.168.1.20:8090/v1/sessions/ses_abc/client');
  });

  test('https is always accepted; http only in development', () {
    expect(insecureApiUrl('https://api.verifner.com', debug: false), isNull);
    expect(insecureApiUrl('HTTPS://api.verifner.com', debug: false), isNull);
    expect(insecureApiUrl('http://192.168.1.20:8090', debug: true), isNull);
    expect(insecureApiUrl('http://api.verifner.com', debug: false),
        contains('https'));
    expect(insecureApiUrl('ftp://x', debug: true), contains('https'));
    expect(insecureApiUrl('api.verifner.com', debug: false), contains('https'));
  });

  test('the session id is escaped in every path', () async {
    final h = FakeHttp([
      Reply(200, {'id': 'x', 'mode': 'test', 'status': 'pending'}),
    ]);
    await VerifNerClient(
      apiUrl: 'https://api.example.com',
      sessionId: 'ses_a/../b',
      clientToken: 'vn_ct_tok',
      httpClient: h,
    ).session();
    expect(h.sent.single.url,
        'https://api.example.com/v1/sessions/ses_a%2F..%2Fb/client');
  });
}
