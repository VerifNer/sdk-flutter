// The account screen. Everything on it comes from the server: the app never
// decides that someone is verified.
import 'package:flutter/widgets.dart';

import 'api.dart';
import 'theme.dart';
import 'ui.dart';

class Home extends StatelessWidget {
  const Home({
    super.key,
    required this.status,
    required this.online,
    required this.starting,
    required this.error,
    required this.onVerify,
    required this.onOpenDev,
  });

  final AccountStatus? status;
  final bool online;
  final bool starting;
  final String? error;
  final VoidCallback onVerify;
  final VoidCallback onOpenDev;

  @override
  Widget build(BuildContext context) {
    final verified = status == AccountStatus.verified;
    final canStart =
        status == AccountStatus.unverified || status == AccountStatus.rejected;
    final display = TextStyle(letterSpacing: -0.4);
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 22,
              children: [
                SizedBox(
                  height: 44,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text.rich(TextSpan(
                        style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: C.text,
                            letterSpacing: -0.4),
                        children: const [
                          TextSpan(text: 'nafa'),
                          TextSpan(
                              text: '.', style: TextStyle(color: C.accent)),
                        ],
                      )),
                      if (status != null) StatusBadge(status!),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: C.surface,
                    border: Border.all(color: C.border),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 14,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const T('Solde', size: 13, color: C.mid),
                          if (!verified)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                border: Border.all(color: C.accent),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const T('Compte limité',
                                  size: 12,
                                  weight: FontWeight.w600,
                                  color: C.accent),
                            ),
                        ],
                      ),
                      Text.rich(TextSpan(
                        style: const TextStyle(
                            fontSize: 36,
                            fontWeight: FontWeight.w700,
                            color: C.text,
                            letterSpacing: -1),
                        children: const [
                          TextSpan(text: '125 000 '),
                          TextSpan(
                              text: 'FCFA',
                              style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w500,
                                  color: C.mid,
                                  letterSpacing: 0)),
                        ],
                      )),
                      if (verified)
                        Row(
                          spacing: 10,
                          children: [
                            Expanded(child: Button('Envoyer', onTap: () {})),
                            Expanded(
                              child: Button('Retirer',
                                  kind: ButtonKind.outline, onTap: () {}),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                if (verified)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 4,
                    children: [
                      T('Tout est débloqué',
                          size: 22, weight: FontWeight.w700, style: display),
                      const _Row(
                          Ic.send, 'Virements', 'Vers un compte ou un numéro'),
                      const _Row(Ic.cash, 'Retrait en agence',
                          'Avec votre pièce d’identité'),
                      const _Row(
                          Ic.card, 'Carte virtuelle', 'Pour payer en ligne'),
                    ],
                  )
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 4,
                    children: [
                      T('Activez votre compte',
                          size: 22, weight: FontWeight.w700, style: display),
                      const _Step(_State.done, 'Numéro de téléphone confirmé'),
                      _Step(
                        switch (status) {
                          AccountStatus.pending ||
                          AccountStatus.review =>
                            _State.busy,
                          AccountStatus.rejected => _State.failed,
                          _ => _State.current,
                        },
                        'Vérifier votre identité',
                        number: 2,
                        sub: switch (status) {
                          AccountStatus.pending =>
                            'Envoyée. Votre compte se met à jour dès que la réponse arrive.',
                          AccountStatus.review =>
                            'Un membre de l’équipe examine vos documents.',
                          AccountStatus.rejected =>
                            'Nous n’avons pas pu confirmer votre identité. Vous pouvez réessayer.',
                          _ => 'Une pièce d’identité et un selfie',
                        },
                      ),
                      const _Step(_State.todo, 'Virements et carte débloqués',
                          number: 3),
                    ],
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              if (!online)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: C.badBg, borderRadius: BorderRadius.circular(12)),
                  child: Row(
                    spacing: 8,
                    children: [
                      const Glyph(Ic.alert, color: C.bad, size: 16),
                      const Expanded(
                        child: T('Serveur de démo injoignable : $serverUrl',
                            size: 13),
                      ),
                    ],
                  ),
                ),
              if (error != null)
                T(error!, size: 13, color: C.bad, align: TextAlign.center),
              if (canStart)
                Button(
                  status == AccountStatus.rejected
                      ? 'Réessayer'
                      : 'Vérifier mon identité',
                  onTap: onVerify,
                  busy: starting,
                  disabled: !online,
                ),
              Button('Mode test · Panneau développeur',
                  kind: ButtonKind.ghost, onTap: onOpenDev),
            ],
          ),
        ),
      ],
    );
  }
}

enum _State { done, current, busy, failed, todo }

class _Step extends StatelessWidget {
  const _Step(this.state, this.title, {this.number, this.sub});
  final _State state;
  final String title;
  final int? number;
  final String? sub;

  @override
  Widget build(BuildContext context) {
    Widget dot(Color bg, Widget child, {Color? ring}) => Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
            border: ring == null ? null : Border.all(color: ring, width: 2),
          ),
          child: child,
        );
    final current = state == _State.current;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        spacing: 14,
        children: [
          switch (state) {
            _State.done =>
              dot(C.okBg, const Glyph(Ic.check, color: C.ok, size: 16)),
            _State.busy =>
              dot(C.infoBg, const Spinner(color: C.info, size: 16)),
            _State.failed =>
              dot(C.badBg, const Glyph(Ic.close, color: C.bad, size: 15)),
            _ => dot(
                const Color(0x00000000),
                T('$number',
                    size: 13,
                    weight: FontWeight.w700,
                    color: current ? C.accent : C.soft),
                ring: current ? C.accent : C.line,
              ),
          },
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                T(
                  title,
                  weight:
                      state == _State.todo ? FontWeight.w400 : FontWeight.w600,
                  color: state == _State.done
                      ? C.mid
                      : state == _State.todo
                          ? C.soft
                          : C.text,
                  style: state == _State.done
                      ? const TextStyle(
                          decoration: TextDecoration.lineThrough,
                          decorationColor: C.mid)
                      : null,
                ),
                if (sub != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: T(sub!, size: 13, color: C.mid, height: 18),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.icon, this.title, this.sub);
  final Ic icon;
  final String title;
  final String sub;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          spacing: 14,
          children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: C.surface, borderRadius: BorderRadius.circular(10)),
              child: Glyph(icon, color: C.accent, size: 16),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  T(title, weight: FontWeight.w600),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: T(sub, size: 13, color: C.mid, height: 18),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}
