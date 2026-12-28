// Follows the server: the account and everything that happened, live. Long
// polling, so it works the same on every phone and network, with no socket.
import 'dart:async';

import 'package:flutter/widgets.dart';

import 'api.dart';

/// The server as the app sees it.
final class ServerFollower extends ChangeNotifier {
  ServerFollower(this.api) {
    unawaited(_loop());
  }

  final Api api;
  bool online = false;
  Account? account;
  WebhookMode? webhook;
  String? webhookUrl;
  String? apiUrl;
  List<LogEntry> log = const [];
  bool _alive = true;
  int _local = -1;

  Future<void> _loop() async {
    var seq = 0;
    while (_alive) {
      try {
        final s = await api.nextState(seq);
        if (!_alive) return;
        // A restarted server counts from zero again: start over.
        if (s.seq < seq) log = const [];
        seq = s.seq;
        online = true;
        account = s.account;
        webhook = s.webhook;
        webhookUrl = s.webhookUrl;
        apiUrl = s.api;
        if (s.log.isNotEmpty) {
          final all = [...log, ...s.log];
          log = all.length > 200 ? all.sublist(all.length - 200) : all;
        }
        notifyListeners();
      } on Object {
        if (!_alive) return;
        online = false;
        notifyListeners();
        await Future<void>.delayed(const Duration(seconds: 2));
      }
    }
  }

  /// Something the app did, for the same timeline (never sent anywhere).
  void addLocal(String title, [String? detail]) {
    log = [
      ...log,
      LogEntry(_local--, DateTime.now(), Actor.app, title, detail: detail),
    ];
    notifyListeners();
  }

  @override
  void dispose() {
    _alive = false;
    api.close();
    super.dispose();
  }
}
