// The example app: the guided flow on a session opened by a server.
//
// The app never holds a secret key. Open a session with your test key on
// your server (or with curl), then pass its id and client token in:
//
//   flutter run \
//     --dart-define=VERIFNER_API_URL=https://api.verifner.com \
//     --dart-define=VERIFNER_SESSION_ID=ses_… \
//     --dart-define=VERIFNER_CLIENT_TOKEN=vn_ct_…
//
// A client token works once and for 15 minutes. Plain widgets, no Material:
// the SDK's screens do not depend on it either.
import 'package:flutter/widgets.dart';
import 'package:verifner_flutter/verifner_flutter.dart';

const _api = String.fromEnvironment('VERIFNER_API_URL',
    defaultValue: 'https://api.verifner.com');
const _session = String.fromEnvironment('VERIFNER_SESSION_ID');
const _token = String.fromEnvironment('VERIFNER_CLIENT_TOKEN');

void main() => runApp(const ExampleApp());

/// Hosts the flow, or says how to start it.
class ExampleApp extends StatefulWidget {
  /// The example app.
  const ExampleApp({super.key});

  @override
  State<ExampleApp> createState() => _ExampleAppState();
}

class _ExampleAppState extends State<ExampleApp> {
  String? _ended;

  @override
  Widget build(BuildContext context) {
    final Widget body;
    if (_session.isEmpty || _token.isEmpty) {
      body = const _Note('Pass a session: see example/README.md.');
    } else if (_ended != null) {
      body = _Note(_ended!);
    } else {
      body = VerifNerFlow(
        sessionId: _session,
        clientToken: _token,
        apiUrl: _api,
        nfc: NfcPolicy.optional,
        // Only what happened, never what the document says: the verdict
        // your server acts on comes from the webhook.
        onComplete: (r) => debugPrint('VerifNer: sent (${r?.verdict.name})'),
        onError: (e) => debugPrint('VerifNer: error ${e.code}'),
        onStep: (s) => debugPrint('VerifNer: step ${s.name}'),
        onExit: () => setState(() => _ended = 'Closed.'),
      );
    }
    return WidgetsApp(
      color: const Color(0xff1d1d1f),
      debugShowCheckedModeBanner: false,
      builder: (context, _) => body,
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: const Color(0xffffffff),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 17, color: Color(0xff1d1d1f))),
          ),
        ),
      );
}
