// The app talks to its own server only (server/bin/server.dart). The server
// holds the secret key and decides; the app shows what it is told.
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Where the demo server is, as the phone sees it.
const serverUrl =
    String.fromEnvironment('SERVER_URL', defaultValue: 'http://localhost:3000');

/// The account's state, as the server holds it.
enum AccountStatus { unverified, pending, verified, review, rejected }

/// Who did something on the timeline.
enum Actor { server, app, verifner }

/// The fictional user's account.
final class Account {
  const Account(this.status, this.sessionId);

  factory Account.fromJson(Map<String, Object?> j) => Account(
        AccountStatus.values.asNameMap()[j['status']] ??
            AccountStatus.unverified,
        j['session_id'] as String?,
      );

  final AccountStatus status;
  final String? sessionId;
}

/// One thing that happened.
final class LogEntry {
  const LogEntry(this.seq, this.at, this.actor, this.title,
      {this.detail, this.json});

  factory LogEntry.fromJson(Map<String, Object?> j) => LogEntry(
        (j['seq'] as num?)?.toInt() ?? 0,
        DateTime.tryParse(j['at'] as String? ?? '')?.toLocal() ??
            DateTime.now(),
        Actor.values.asNameMap()[j['actor']] ?? Actor.server,
        j['title'] as String? ?? '',
        detail: j['detail'] as String?,
        json: j['json'],
      );

  final int seq;
  final DateTime at;
  final Actor actor;
  final String title;
  final String? detail;

  /// The event as the server shows it: the decision, never the document.
  final Object? json;
}

/// How webhooks reach the server.
enum WebhookMode { forward, registered, none }

/// What the server answered to a long poll.
final class ServerState {
  const ServerState(this.seq, this.account, this.webhook, this.webhookUrl,
      this.api, this.log);

  factory ServerState.fromJson(Map<String, Object?> j) {
    final w = j['webhook'];
    final hook = w is Map<String, Object?> ? w : const <String, Object?>{};
    final log = j['log'];
    return ServerState(
      (j['seq'] as num?)?.toInt() ?? 0,
      Account.fromJson(j['account'] as Map<String, Object?>? ?? const {}),
      WebhookMode.values.asNameMap()[hook['mode']] ?? WebhookMode.none,
      hook['url'] as String?,
      j['api'] as String? ?? '',
      [
        if (log is List)
          for (final e in log)
            if (e is Map<String, Object?>) LogEntry.fromJson(e),
      ],
    );
  }

  final int seq;
  final Account account;
  final WebhookMode webhook;
  final String? webhookUrl;
  final String api;
  final List<LogEntry> log;
}

/// What the app needs to show the flow.
final class Session {
  const Session(this.sessionId, this.clientToken, this.apiUrl);
  final String sessionId;
  final String clientToken;
  final String apiUrl;
}

/// Test scenarios: any photo, a set outcome (test keys only).
enum Scenario { verified, review, rejected, expired, faceMismatch }

extension on Scenario {
  String get wire => this == Scenario.faceMismatch ? 'face_mismatch' : name;
}

/// The server's calls.
final class Api {
  Api([http.Client? client]) : _http = client ?? http.Client();
  final http.Client _http;

  Future<Map<String, Object?>> _call(String path, {Object? body}) async {
    final uri = Uri.parse('$serverUrl$path');
    final r = body == null
        ? await _http.get(uri)
        : await _http.post(uri,
            headers: {'content-type': 'application/json'},
            body: jsonEncode(body));
    if (r.statusCode < 200 || r.statusCode > 299) {
      throw http.ClientException('$path: ${r.statusCode}', uri);
    }
    final j = jsonDecode(r.body);
    return j is Map<String, Object?> ? j : const {};
  }

  /// A session for the signed-in user, from the server.
  Future<Session> openSession(Scenario? scenario) async {
    final j = await _call('/api/session',
        body: {if (scenario != null) 'scenario': scenario.wire});
    return Session(j['sessionId'] as String, j['clientToken'] as String,
        j['apiUrl'] as String);
  }

  /// The photos went through (the verdict comes by webhook).
  Future<void> submitted(String sessionId) =>
      _call('/api/submitted', body: {'sessionId': sessionId});

  /// Back to an unverified account.
  Future<void> resetAccount() => _call('/api/reset', body: const {});

  /// Answers at once if anything happened after [after], else within 25 s.
  Future<ServerState> nextState(int after) async =>
      ServerState.fromJson(await _call('/api/state?after=$after&wait=1')
          .timeout(const Duration(seconds: 30)));

  void close() => _http.close();
}
