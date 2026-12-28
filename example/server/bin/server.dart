// The example app's server: what your own backend does around VerifNer, with
// nothing but Dart. It holds the secret key (never the app), opens a session
// for the signed-in user, receives the webhook, checks its signature, updates
// the account and tells the app. One fictional user, kept in memory.
//
//   VERIFNER_API_KEY=vn_test_… VERIFNER_WEBHOOK_SECRET=… dart run bin/server.dart
//
// Webhooks reach it one of two ways:
//   - on your machine: `npx @verifner/cli listen --forward localhost:3000/webhooks/verifner`
//     prints a secret: pass it as VERIFNER_WEBHOOK_SECRET;
//   - at a public https address (a tunnel, a deployed copy): set PUBLIC_URL and
//     the server registers its own endpoint with POST /v1/webhooks once, and
//     keeps the secret it gets back in example/server/.webhook.json.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:verifner_example_server/signature.dart';

final _env = Platform.environment;
final String api = (_env['VERIFNER_API_URL'] ?? 'https://api.verifner.com')
    .replaceFirst(RegExp(r'/$'), '');
final String? key = _env['VERIFNER_API_KEY'];
final int port = int.tryParse(_env['PORT'] ?? '') ?? 3000;
final String? publicUrl = _env['PUBLIC_URL']?.replaceFirst(RegExp(r'/$'), '');
const hookPath = '/webhooks/verifner';
final File hookFile = File.fromUri(Platform.script.resolve('../.webhook.json'));

/// No webhook this long after the photos: read the session instead.
const fallbackAfter = Duration(seconds: 20);

String? secret = _env['VERIFNER_WEBHOOK_SECRET'];
Map<String, Object?> webhook = {
  'mode': secret != null ? 'forward' : 'none',
  'url': null,
};

// ── The account and what happened to it ────────────────────────────────

const user = 'demo-42';
final Map<String, Object?> account = {
  'user_id': user,
  'status': 'unverified',
  'session_id': null,
  'verification_id': null,
  'updated_at': _now(),
};

/// The session whose verdict is in: the app's "photos sent" may arrive after
/// the webhook.
String? decidedSession;
final List<Map<String, Object?>> log = [];
int seq = 0;
final Set<void Function()> waiting = {};
final Set<String> seen = {};

String _now() => DateTime.now().toUtc().toIso8601String();

void note(String actor, String title, {String? detail, Object? json}) {
  log.add({
    'seq': ++seq,
    'at': _now(),
    'actor': actor,
    'title': title,
    if (detail != null) 'detail': detail,
    if (json != null) 'json': json,
  });
  if (log.length > 200) log.removeAt(0);
  final wake = [...waiting];
  waiting.clear();
  for (final w in wake) {
    w();
  }
}

void setStatus(String status) {
  account['status'] = status;
  account['updated_at'] = _now();
}

const statuses = {'verified', 'review', 'rejected'};
const label = {
  'unverified': 'non vérifié',
  'pending': 'en cours',
  'verified': 'vérifié',
  'review': 'en revue',
  'rejected': 'refusé',
};

/// A verdict reached the server, by webhook or by reading the session.
void decide(Object? verdict, Object? verificationId, String how) {
  if (verdict is! String || !statuses.contains(verdict)) return;
  account['verification_id'] = verificationId;
  decidedSession = account['session_id'] as String?;
  setStatus(verdict);
  note('server', 'Compte mis à jour : ${label[verdict]}', detail: how);
}

// ── VerifNer, with the secret key ──────────────────────────────────────

final HttpClient _http = HttpClient();

Future<Map<String, Object?>> verifner(String method, String path,
    [Map<String, Object?>? body]) async {
  final req = await _http.openUrl(method, Uri.parse('$api$path'));
  req.headers.set('authorization', 'Bearer $key');
  if (body != null) {
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode(body));
  }
  final res = await req.close();
  final text = await res.transform(utf8.decoder).join();
  Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    json = null;
  }
  if (res.statusCode < 200 || res.statusCode > 299) {
    final error = json is Map ? json['error'] : null;
    final code = error is Map ? error['code'] ?? '' : '';
    throw HttpException('$method $path: ${res.statusCode} $code'.trim());
  }
  return json is Map<String, Object?> ? json : {};
}

Future<void> registerWebhook() async {
  final url = '$publicUrl$hookPath';
  Map<String, Object?>? saved;
  try {
    final j = jsonDecode(await hookFile.readAsString());
    if (j is Map<String, Object?>) saved = j;
  } on Object {
    saved = null;
  }
  if (saved != null && saved['url'] == url && saved['secret'] is String) {
    secret = saved['secret'] as String;
  } else {
    // Created once per address: the secret is only ever shown at creation.
    final ep = await verifner('POST', '/v1/webhooks',
        {'url': url, 'description': 'App démo Flutter'});
    secret = ep['secret'] as String?;
    await hookFile.writeAsString(
        jsonEncode({'url': url, 'id': ep['id'], 'secret': secret}));
    if (!Platform.isWindows) {
      await Process.run('chmod', ['600', hookFile.path]);
    }
    note('server', 'Endpoint de webhook enregistré',
        detail: 'POST /v1/webhooks → $url');
  }
  webhook = {'mode': 'registered', 'url': url};
}

/// What the panel shows of an event: the decision, never what was read on
/// the document.
Map<String, Object?> shown(Map<String, Object?> e) {
  final d = e['data'];
  final data = d is Map<String, Object?> ? d : const <String, Object?>{};
  return {
    'id': e['id'],
    'type': e['type'],
    'created_at': e['created_at'],
    'data': {
      'id': data['id'],
      'mode': data['mode'],
      'verdict': data['verdict'],
      'final_verdict': data['final_verdict'],
      'score': data['score'],
      'document_type': data['document_type'],
      'metadata': data['metadata'],
    },
  };
}

// ── HTTP ───────────────────────────────────────────────────────────────

Future<String> readBody(HttpRequest req) => utf8.decoder.bind(req).join();

Map<String, Object?> readJson(String text) {
  if (text.trim().isEmpty) return {};
  final j = jsonDecode(text);
  return j is Map<String, Object?> ? j : {};
}

Future<void> send(HttpRequest req, int status, Object body) async {
  final res = req.response
    ..statusCode = status
    ..headers.contentType = ContentType.json
    ..write(jsonEncode(body));
  await res.close();
}

Map<String, Object?> state(int after) => {
      'seq': seq,
      'account': account,
      'webhook': webhook,
      'api': api,
      'log': [
        for (final e in log)
          if ((e['seq'] as int) > after) e
      ],
    };

Future<void> handle(HttpRequest req) async {
  final path = req.uri.path;
  final method = req.method;

  // The app follows the account: answers at once if something happened
  // since `after`, else waits up to 25 s for the next thing (long polling).
  if (method == 'GET' && path == '/api/state') {
    final after = int.tryParse(req.uri.queryParameters['after'] ?? '') ?? 0;
    if (req.uri.queryParameters['wait'] != '1' || seq > after) {
      return send(req, 200, state(after));
    }
    final done = Completer<void>();
    late final void Function() wake;
    final timer = Timer(const Duration(seconds: 25), () {
      waiting.remove(wake);
      if (!done.isCompleted) done.complete();
    });
    wake = () {
      timer.cancel();
      if (!done.isCompleted) done.complete();
    };
    waiting.add(wake);
    await done.future;
    try {
      await send(req, 200, state(after));
    } on Object {
      // The app went away meanwhile (closed, restarted): nothing to tell it.
    }
    return;
  }

  // A session for the signed-in user. The app gets the id and the client
  // token, nothing else; the user id rides in metadata and comes back in
  // the webhook. A test key may pick a scenario: any photo, a set verdict.
  if (method == 'POST' && path == '/api/session') {
    final scenario = readJson(await readBody(req))['scenario'];
    final s = await verifner('POST', '/v1/sessions', {
      'reference': 'demo-${DateTime.now().millisecondsSinceEpoch}',
      'metadata': {'user_id': user},
      if (scenario is String) 'scenario': scenario,
    });
    account['session_id'] = s['id'];
    note('server', 'Session ouverte',
        detail:
            'POST /v1/sessions${scenario is String ? ' · scénario $scenario' : ''}');
    return send(req, 200, {
      'sessionId': s['id'],
      'clientToken': s['client_token'],
      'apiUrl': api,
    });
  }

  // The app says the photos went through. The verdict comes from VerifNer,
  // never from the app: this only shows "in progress" meanwhile.
  if (method == 'POST' && path == '/api/submitted') {
    final sessionId = readJson(await readBody(req))['sessionId'];
    if (sessionId != account['session_id']) {
      return send(req, 409, {'error': 'not the current session'});
    }
    final status = account['status'];
    if (decidedSession == sessionId) {
      note('app', 'Photos envoyées',
          detail: 'le verdict était déjà arrivé par le webhook');
    } else if (status == 'unverified' || status == 'rejected') {
      setStatus('pending');
      note('app', 'Photos envoyées',
          detail: 'le parcours a terminé, le compte attend le verdict');
    }
    // The webhook is the way; this is the safety net if it never comes.
    Timer(fallbackAfter, () => unawaited(fallback(sessionId as String)));
    return send(req, 200, {'ok': true});
  }

  if (method == 'POST' && path == '/api/reset') {
    account['session_id'] = null;
    account['verification_id'] = null;
    decidedSession = null;
    setStatus('unverified');
    note('server', 'Compte remis à zéro');
    return send(req, 200, {'ok': true});
  }

  // The webhook. Answer 2xx fast: VerifNer retries anything else.
  if (method == 'POST' && path == hookPath) {
    final body = await readBody(req);
    if (!signatureOk(req.headers.value('verifner-signature'), body, secret)) {
      note('verifner', 'Webhook refusé : signature invalide',
          detail: secret != null
              ? 'vérifiez VERIFNER_WEBHOOK_SECRET'
              : 'aucun secret configuré');
      return send(req, 400, {'error': 'bad signature'});
    }
    await send(req, 200, {'ok': true});
    final event = readJson(body);
    final id = event['id'];
    if (id is! String || !seen.add(id)) return; // a retry already handled
    note('verifner', '${event['type']} reçu',
        detail: 'signature HMAC valide', json: shown(event));
    final data = event['data'];
    if (event['type'] == 'verification.completed' &&
        data is Map<String, Object?>) {
      final meta = data['metadata'];
      if (meta is Map && meta['user_id'] == user) {
        // After a human review VerifNer sends the event again with
        // final_verdict.
        final human = data['final_verdict'] != null;
        decide(data['final_verdict'] ?? data['verdict'], data['id'],
            human ? 'décision humaine (final_verdict)' : 'par le webhook');
      }
    }
    return;
  }

  return send(req, 404, {'error': 'not found'});
}

Future<void> fallback(String sessionId) async {
  if (account['session_id'] != sessionId || account['status'] != 'pending') {
    return;
  }
  try {
    final s = await verifner('GET', '/v1/sessions/$sessionId');
    if (account['status'] != 'pending') return;
    final r = s['result'];
    if (r is Map) {
      decide(
          r['final_verdict'] ?? r['verdict'],
          s['verification_id'],
          'pas de webhook après ${fallbackAfter.inSeconds} s : '
          'lu avec GET /v1/sessions/:id');
    }
  } on Object catch (e) {
    note('server', 'Lecture de la session impossible', detail: '$e');
  }
}

Future<void> main() async {
  if (key == null || !key!.startsWith('vn_test_')) {
    stderr.writeln('Set VERIFNER_API_KEY to a test key (vn_test_…, console → '
        'Clés API). The demo never uses a live key.');
    exit(1);
  }
  // Every interface: a phone on the same network can reach it too.
  final server = await HttpServer.bind(InternetAddress.anyIPv4, port);
  server.listen((req) {
    unawaited(handle(req).catchError((Object e) async {
      note('server', 'Erreur', detail: '$e');
      try {
        await send(req, 502, {'error': '$e'});
      } on Object {
        // Headers already sent.
      }
    }));
  });
  if (publicUrl != null) {
    try {
      await registerWebhook();
    } on Object catch (e) {
      stderr.writeln('webhook registration failed: $e');
    }
  }
  stdout.writeln('demo server on http://localhost:$port  (API $api)');
  final mode = webhook['mode'];
  if (mode == 'registered') {
    stdout.writeln('webhooks: ${webhook['url']}');
  } else if (mode == 'forward') {
    stdout.writeln('webhooks: forwarded to http://localhost:$port$hookPath');
  } else {
    stdout.writeln('webhooks: none yet. Run `npx @verifner/cli listen '
        '--forward localhost:$port$hookPath` and restart with '
        'VERIFNER_WEBHOOK_SECRET, or set PUBLIC_URL.');
  }
  note('server', 'Serveur démarré',
      detail: mode == 'none'
          ? 'pas de webhook configuré'
          : mode == 'forward'
              ? 'webhooks renvoyés par la CLI'
              : 'endpoint de webhook enregistré');
}
