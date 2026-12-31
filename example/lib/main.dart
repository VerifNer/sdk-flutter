// Nafa, a fictional fintech, verifies its users with VerifNer:
//   1. the server opens a session with the secret key (server/bin/server.dart);
//   2. the app shows VerifNerFlow with that session, in Nafa's colours;
//   3. VerifNer sends the verdict to the server's webhook, which updates the
//      account, and the app follows the account live.
// The developer panel shows each step as it happens. Plain widgets, no
// Material: the SDK's screens do not depend on it either.
//
//   flutter run --dart-define=SERVER_URL=http://localhost:3000
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:verifner_flutter/verifner_flutter.dart';

import 'api.dart';
import 'dev_panel.dart';
import 'home.dart';
import 'server_state.dart';
import 'theme.dart';

void main() {
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  runApp(const NafaApp());
}

class NafaApp extends StatelessWidget {
  const NafaApp({super.key});

  @override
  Widget build(BuildContext context) => WidgetsApp(
        title: 'Nafa',
        color: C.accent,
        debugShowCheckedModeBanner: false,
        textStyle: const TextStyle(fontSize: 15, color: C.text),
        pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) =>
            PageRouteBuilder<T>(
                settings: settings,
                pageBuilder: (context, _, __) => builder(context)),
        home: const Nafa(),
      );
}

class Nafa extends StatefulWidget {
  const Nafa({super.key});

  @override
  State<Nafa> createState() => _NafaState();
}

class _NafaState extends State<Nafa> {
  final Api _api = Api();
  late final ServerFollower _server = ServerFollower(Api());
  Session? _session;
  Scenario? _scenario;
  // The chip is read when the phone can and the app has
  // verifner_flutter_nfc (example/README.md).
  NfcPolicy _nfc = NfcPolicy.optional;
  bool _devOpen = false;
  bool _starting = false;
  String? _error;

  @override
  void dispose() {
    _server.dispose();
    _api.close();
    super.dispose();
  }

  Future<void> _verify() async {
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      final s = await _api.openSession(_scenario);
      if (mounted) setState(() => _session = s);
    } on Object catch (e) {
      _server.addLocal('Session refusée par le serveur', '$e');
      if (mounted) {
        setState(() => _error =
            'Impossible d’ouvrir une session. Le serveur de démo a-t-il une clé de test ?');
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    if (session != null) {
      return VerifNerFlow(
        key: ValueKey(session.sessionId),
        sessionId: session.sessionId,
        clientToken: session.clientToken,
        apiUrl: session.apiUrl,
        lang: Lang.fr,
        theme: ThemeChoice.dark,
        nfc: _nfc,
        // Nafa's colours (theme.dart).
        appearance: flowAppearance,
        // Only "the photos went through": the verdict reaches the server by
        // webhook, and the account follows it.
        onComplete: (_) =>
            unawaited(_api.submitted(session.sessionId).catchError((_) {})),
        // A code for the timeline, never what the document says.
        onError: (e) => _server.addLocal('Erreur dans le parcours', e.code),
        onExit: () => setState(() => _session = null),
      );
    }
    return PopScope(
      // Android back closes the panel first.
      canPop: !_devOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _devOpen = false);
      },
      child: ColoredBox(
        color: C.bg,
        child: ListenableBuilder(
          listenable: _server,
          builder: (context, _) => Stack(
            children: [
              SafeArea(
                child: Home(
                  status: _server.account?.status,
                  online: _server.online,
                  starting: _starting,
                  error: _error,
                  onVerify: () => unawaited(_verify()),
                  onOpenDev: () => setState(() => _devOpen = true),
                ),
              ),
              if (_devOpen)
                DevPanel(
                  onClose: () => setState(() => _devOpen = false),
                  online: _server.online,
                  api: _server.apiUrl,
                  webhook: _server.webhook,
                  webhookUrl: _server.webhookUrl,
                  log: _server.log,
                  scenario: _scenario,
                  onScenario: (s) => setState(() => _scenario = s),
                  nfc: _nfc,
                  onNfc: (n) => setState(() => _nfc = n),
                  onReset: () =>
                      unawaited(_api.resetAccount().catchError((_) {})),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
