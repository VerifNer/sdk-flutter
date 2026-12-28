// What a developer wants to see during a demo: where the verification is,
// what the server received, and a way to try each outcome.
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:verifner_flutter/verifner_flutter.dart';

import 'api.dart';
import 'theme.dart';
import 'ui.dart';

const _scenarios = <(Scenario?, String)>[
  (null, 'Photos réelles'),
  (Scenario.verified, 'Vérifiée'),
  (Scenario.review, 'En revue'),
  (Scenario.rejected, 'Refusée'),
  (Scenario.expired, 'Pièce expirée'),
  (Scenario.faceMismatch, 'Autre visage'),
];

const _nfc = <(NfcPolicy, String)>[
  (NfcPolicy.off, 'Désactivée'),
  (NfcPolicy.optional, 'Optionnelle'),
  (NfcPolicy.required, 'Obligatoire'),
];

(String, Color) _actor(Actor a) => switch (a) {
      Actor.server => ('Serveur', C.accent),
      Actor.app => ('App', C.info),
      Actor.verifner => ('VerifNer', C.ok),
    };

String _time(DateTime t) => [t.hour, t.minute, t.second]
    .map((n) => n.toString().padLeft(2, '0'))
    .join(':');

/// Where the latest attempt is, read from the timeline since its session
/// opened.
({bool app, bool verifner, bool webhook, bool account}) progress(
    List<LogEntry> log) {
  final sorted = [...log]..sort((a, b) => a.at.compareTo(b.at));
  final from = sorted.lastIndexWhere((e) => e.title == 'Session ouverte');
  final since = from < 0 ? const <LogEntry>[] : sorted.sublist(from);
  bool has(bool Function(LogEntry) test) => since.any(test);
  final hook =
      has((e) => e.actor == Actor.verifner && e.title.endsWith('reçu'));
  final updated = has((e) => e.title.startsWith('Compte mis à jour'));
  return (
    app: has(
        (e) => e.title == 'Photos envoyées' || e.title == 'Parcours terminé'),
    verifner: hook || updated,
    webhook: hook,
    account: updated,
  );
}

class DevPanel extends StatelessWidget {
  const DevPanel({
    super.key,
    required this.onClose,
    required this.online,
    required this.api,
    required this.webhook,
    required this.webhookUrl,
    required this.log,
    required this.scenario,
    required this.onScenario,
    required this.nfc,
    required this.onNfc,
    required this.onReset,
  });

  final VoidCallback onClose;
  final bool online;
  final String? api;
  final WebhookMode? webhook;
  final String? webhookUrl;
  final List<LogEntry> log;
  final Scenario? scenario;
  final ValueChanged<Scenario?> onScenario;
  final NfcPolicy nfc;
  final ValueChanged<NfcPolicy> onNfc;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final done = progress(log);
    final newest = [...log]..sort((a, b) => b.at.compareTo(a.at));
    final lastEvent = newest.where((e) => e.json != null).firstOrNull;
    final media = MediaQuery.of(context);
    Widget label(String text) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: T(text, size: 13, weight: FontWeight.w600, color: C.mid),
        );
    Widget hint(String text) => T(text, size: 12, color: C.soft, height: 17);
    Widget chips<V>(List<(V, String)> options, V value, ValueChanged<V> pick) =>
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (code, text) in options)
              Semantics(
                inMutuallyExclusiveGroup: true,
                checked: code == value,
                button: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => pick(code),
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: code == value ? C.accent : null,
                      border:
                          Border.all(color: code == value ? C.accent : C.line),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: T(text,
                        size: 13,
                        weight: FontWeight.w600,
                        color: code == value ? C.onAccent : C.text),
                  ),
                ),
              ),
          ],
        );
    return Stack(
      children: [
        Positioned.fill(
          child: Semantics(
            label: 'Fermer le panneau',
            button: true,
            child: GestureDetector(
              onTap: onClose,
              child: const ColoredBox(color: Color(0x80000000)),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            constraints: BoxConstraints(maxHeight: media.size.height * 0.88),
            padding: EdgeInsets.only(bottom: media.padding.bottom + 12),
            decoration: BoxDecoration(
              color: C.surface2,
              border: Border.all(color: C.border),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(top: 10),
                  decoration: BoxDecoration(
                      color: const Color(0xff39424c),
                      borderRadius: BorderRadius.circular(2)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 6, 8, 0),
                  child: Row(
                    children: [
                      const Expanded(
                        child: T('Panneau développeur',
                            size: 18, weight: FontWeight.w700),
                      ),
                      Semantics(
                        label: 'Fermer',
                        button: true,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onClose,
                          child: const SizedBox(
                            width: 44,
                            height: 44,
                            child: Center(
                                child: Glyph(Ic.close, color: C.mid, size: 20)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              _Node(Ic.phone, 'App', done.app),
                              _Node(Ic.shield, 'VerifNer', done.verifner),
                              _Node(Ic.arrow, 'Webhook', done.webhook),
                              _Node(Ic.user, 'Compte', done.account),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                              color: C.bg,
                              borderRadius: BorderRadius.circular(12)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 8,
                            children: [
                              _Line('Serveur',
                                  '$serverUrl · ${online ? 'connecté' : 'injoignable'}',
                                  ok: online),
                              _Line('API', api ?? '…'),
                              _Line(
                                'Webhooks',
                                switch (webhook) {
                                  WebhookMode.registered =>
                                    'endpoint enregistré : $webhookUrl',
                                  WebhookMode.forward =>
                                    'renvoyés par la CLI (verifner listen --forward)',
                                  _ =>
                                    'aucun : lancez verifner listen --forward (voir le README)',
                                },
                                ok: webhook == null
                                    ? null
                                    : webhook != WebhookMode.none,
                              ),
                            ],
                          ),
                        ),
                        label('Scénario de la prochaine vérification'),
                        chips(_scenarios, scenario, onScenario),
                        hint(scenario != null
                            ? 'Clé de test : n’importe quelle photo suffit, le verdict est fixé par le scénario.'
                            : 'Les photos sont vraiment analysées. Utilisez un spécimen, jamais la pièce d’une vraie personne.'),
                        label('Lecture de la puce (NFC)'),
                        chips(_nfc, nfc, onNfc),
                        hint(switch (nfc) {
                          NfcPolicy.required =>
                            'Pas de puce, pas de vérification : un téléphone sans NFC s’arrête.',
                          NfcPolicy.optional =>
                            'Passeport et carte biométrique : la puce est lue si le téléphone peut, sinon on continue sans.',
                          NfcPolicy.off => 'Photos seulement.',
                        }),
                        label('Ce qui s’est passé'),
                        if (newest.isEmpty) hint('Rien pour l’instant.'),
                        for (final e in newest.take(30)) _Entry(e),
                        if (lastEvent != null) ...[
                          label('Dernier événement reçu'),
                          Container(
                            constraints: const BoxConstraints(maxHeight: 260),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                                color: C.code,
                                borderRadius: BorderRadius.circular(12)),
                            child: SingleChildScrollView(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: T(
                                  const JsonEncoder.withIndent('  ')
                                      .convert(lastEvent.json),
                                  size: 11.5,
                                  height: 17,
                                  color: C.mid,
                                  style: mono,
                                ),
                              ),
                            ),
                          ),
                        ],
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Button('Remettre le compte à zéro',
                              kind: ButtonKind.outline, onTap: onReset),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Node extends StatelessWidget {
  const _Node(this.icon, this.label, this.on);
  final Ic icon;
  final String label;
  final bool on;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Semantics(
          label: '$label : ${on ? 'fait' : 'en attente'}',
          excludeSemantics: true,
          child: Column(
            spacing: 6,
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: on ? C.okBg : C.surface,
                    borderRadius: BorderRadius.circular(12)),
                child: Glyph(icon, color: on ? C.ok : C.soft, size: 18),
              ),
              T(label,
                  size: 12,
                  weight: FontWeight.w600,
                  color: on ? C.text : C.soft),
            ],
          ),
        ),
      );
}

class _Line extends StatelessWidget {
  const _Line(this.k, this.v, {this.ok});
  final String k;
  final String v;
  final bool? ok;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          T(k.toUpperCase(),
              size: 11,
              weight: FontWeight.w600,
              color: C.soft,
              style: const TextStyle(letterSpacing: 0.5)),
          T(v, size: 13, color: ok == false ? C.bad : C.mid),
        ],
      );
}

class _Entry extends StatelessWidget {
  const _Entry(this.e);
  final LogEntry e;

  @override
  Widget build(BuildContext context) {
    final (name, color) = _actor(e.actor);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        SizedBox(
          width: 58,
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: T(_time(e.at), size: 11, color: C.soft, style: mono),
          ),
        ),
        Container(
          width: 6,
          height: 6,
          margin: const EdgeInsets.only(top: 7),
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(TextSpan(
                style: const TextStyle(fontSize: 13, color: C.text),
                children: [
                  TextSpan(
                      text: '$name ',
                      style:
                          TextStyle(color: color, fontWeight: FontWeight.w600)),
                  TextSpan(text: e.title),
                ],
              )),
              if (e.detail != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: T(e.detail!, size: 12, color: C.soft),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
