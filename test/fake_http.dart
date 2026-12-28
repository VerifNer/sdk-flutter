// A scripted HTTP client: each request answers with the next step, and the
// test can see what was sent and drive how fast the body is read.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

sealed class Step {}

/// Read the whole body, then answer.
final class Reply extends Step {
  Reply(this.status, [this.body]);
  final int status;
  final Object? body;
}

/// Fail at once, as a dropped connection does.
final class Drop extends Step {}

/// The test reads the body and answers (or never does) itself.
final class Drive extends Step {
  Drive(this.driver);
  final Future<http.StreamedResponse> Function(FakeRequest r) driver;
}

http.StreamedResponse reply(int status, [Object? body]) =>
    http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(body))),
      status,
      headers: {'content-type': 'application/json'},
    );

final class FakeRequest {
  FakeRequest(this.request, this.body);
  final http.BaseRequest request;
  final Stream<List<int>> body;
  final List<int> received = [];
  bool aborted = false;

  String get url => request.url.toString();
  String? header(String name) => request.headers[name];

  /// Reads the whole body.
  Future<void> drain() async {
    await for (final c in body) {
      received.addAll(c);
    }
  }

  String get _text => latin1.decode(received);

  /// The multipart fields, in the order sent.
  List<String> get fields => [
        for (final m in RegExp(r'(?<!file)name="([^"]+)"').allMatches(_text))
          m[1]!,
      ];

  /// A text field's value.
  String? field(String name) =>
      RegExp('name="$name"\r\n(?:[^\r\n]+\r\n)*\r\n(.*?)\r\n--', dotAll: true)
          .firstMatch(_text)?[1];
}

final class FakeHttp extends http.BaseClient {
  FakeHttp(this.steps);
  final List<Step> steps;
  final List<FakeRequest> sent = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final r = FakeRequest(request, request.finalize());
    sent.add(r);
    if (request is http.Abortable) {
      unawaited(request.abortTrigger?.then((_) => r.aborted = true));
    }
    if (steps.isEmpty) throw StateError('unexpected request ${r.url}');
    switch (steps.removeAt(0)) {
      case Drop():
        throw http.ClientException('dropped');
      case Reply(:final status, :final body):
        await r.drain();
        return reply(status, body);
      case Drive(:final driver):
        return driver(r);
    }
  }
}
