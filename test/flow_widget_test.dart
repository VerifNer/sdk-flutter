// The whole flow driven as a person would, against a scripted API: no
// network, no camera. The gallery stands in for the camera.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifner_flutter/src/l10n/copy.dart';
import 'package:verifner_flutter/src/native/image_ops.dart';
import 'package:verifner_flutter/src/native/system.dart';
import 'package:verifner_flutter/src/ui/icons.dart';
import 'package:verifner_flutter/src/ui/kit.dart' show Illustration;
import 'package:verifner_flutter/src/ui/screens.dart' show Consent;
import 'package:verifner_flutter/src/ui/svg.dart';
import 'package:verifner_flutter/verifner_flutter.dart';

import 'fake_http.dart';

final class _Ops implements ImageOps {
  _Ops(this.dir);
  final Directory dir;
  final discarded = <String>[];
  var n = 0;

  @override
  Future<Cropped> crop(
      String path, Rect region, Size output, double quality) async {
    final f = File('${dir.path}/crop${n++}.jpg')
      ..writeAsBytesSync(List.filled(2048, 7));
    return Cropped(f.path, output.width.round(), output.height.round(), 2048);
  }

  @override
  Future<Size> size(String path) async => const Size(1600, 1200);

  @override
  Future<Uint8List> encodeJpeg(
          Uint8List rgba, int width, int height, double quality) async =>
      Uint8List.fromList([1, 2, 3]);

  @override
  Future<void> discard(String path) async => discarded.add(path);
}

final class _Links implements SystemLinks {
  final opened = <String>[];
  @override
  Future<bool> openAppSettings() async => true;
  @override
  Future<bool> openNfcSettings() async => false;
  @override
  Future<bool> openUrl(String url) async {
    opened.add(url);
    return true;
  }
}

Map<String, Object?> _session({
  String status = 'pending',
  Map<String, Object?>? branding,
  bool training = false,
}) =>
    {
      'id': 'ses_abc',
      'mode': 'test',
      'status': status,
      'document_type': null,
      'training': training,
      if (branding != null) 'branding': branding,
    };

const _result = {
  'id': 'vrf_abcdef',
  'verdict': 'verified',
  'score': 0.97,
  'document_type': 'passport',
  'latency_ms': 4200,
  'created_at': '2026-10-02T10:00:00.000Z',
};

late Directory _dir;

void main() {
  setUp(() => _dir = Directory.systemTemp.createTempSync('vn_flow'));
  tearDown(() => _dir.deleteSync(recursive: true));

  /// A phone-sized screen.
  void phone(WidgetTester t) {
    t.view.physicalSize = const Size(1200, 2700);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
  }

  /// Lets real I/O (files, the fake HTTP client) run, then draws.
  /// The flow's own timers are the test's fake ones, so both clocks move.
  Future<void> settle(WidgetTester t, [int rounds = 4]) async {
    for (var i = 0; i < rounds; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)));
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> tapText(WidgetTester t, Copy c, [Lang lang = Lang.fr]) async {
    final target = find.text(c.of(lang)).last;
    await t.ensureVisible(target);
    await t.pump();
    await t.tap(target);
    await settle(t);
  }

  Widget host(VerifNerFlow flow) =>
      Directionality(textDirection: TextDirection.ltr, child: flow);

  ({
    VerifNerFlow flow,
    FakeHttp http,
    List<VerificationResult?> done,
    List<VerifNerFlowError> errors,
    List<FlowStep> steps,
    _Links links,
    List<int> exits,
  }) build(
    List<Step> api, {
    DocumentType? documentType = DocumentType.passport,
    bool selfie = false,
    bool showVerdict = false,
    bool withGallery = true,
    bool exit = true,
    Appearance? appearance,
  }) {
    final http = FakeHttp(api);
    final done = <VerificationResult?>[];
    final errors = <VerifNerFlowError>[];
    final steps = <FlowStep>[];
    final links = _Links();
    final exits = <int>[];
    final picked = File('${_dir.path}/picked.jpg')
      ..writeAsBytesSync(List.filled(4096, 1));
    final flow = VerifNerFlow(
      sessionId: 'ses_abc',
      clientToken: 'vn_ct_tok',
      apiUrl: 'https://api.example.com',
      documentType: documentType,
      selfie: selfie,
      showVerdict: showVerdict,
      precheck: false,
      flags: null,
      faceModel: null,
      pickImage: withGallery ? () async => ImageFile(picked.path) : null,
      onComplete: done.add,
      onError: errors.add,
      onStep: steps.add,
      onExit: exit ? () => exits.add(exits.length) : null,
      appearance: appearance,
      httpClient: http,
      imageOps: _Ops(_dir),
      systemLinks: links,
    );
    return (
      flow: flow,
      http: http,
      done: done,
      errors: errors,
      steps: steps,
      links: links,
      exits: exits,
    );
  }

  testWidgets('passport from the gallery: welcome, prepare, review, sent',
      (t) async {
    final f = build([Reply(200, _session()), Reply(201, _result)]);
    phone(t);
    await t.pumpWidget(host(f.flow));
    await settle(t);
    expect(find.text(Copy.welcomeTitle.of(Lang.fr)), findsOneWidget);
    expect(find.text(Copy.testMode.of(Lang.fr).toUpperCase()), findsOneWidget,
        reason: 'a test session says so');

    await tapText(t, Copy.start);
    // A passport was asked for: no document picker.
    expect(find.text(Copy.prepTitle.of(Lang.fr)), findsOneWidget);

    await tapText(t, Copy.uploadTile);
    await settle(t);
    expect(find.text(Copy.reviewTitle.of(Lang.fr)), findsOneWidget);

    await tapText(t, Copy.confirm);
    await settle(t, 12);
    expect(f.done.single?.verdict, Verdict.verified);
    expect(find.text(Copy.doneTitle.of(Lang.fr)), findsOneWidget,
        reason: 'the verdict stays hidden by default');

    final upload = f.http.sent.last;
    expect(upload.url, 'https://api.example.com/v1/sessions/ses_abc/verify');
    expect(upload.fields, ['front']);
    expect(f.steps, [
      FlowStep.intro,
      FlowStep.prepare,
      FlowStep.review,
      FlowStep.uploading,
      FlowStep.result,
    ]);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('showVerdict shows the verdict, never the reasons', (t) async {
    final f =
        build([Reply(200, _session()), Reply(201, _result)], showVerdict: true);
    phone(t);
    await t.pumpWidget(host(f.flow));
    await settle(t);
    await tapText(t, Copy.start);
    await tapText(t, Copy.uploadTile);
    await settle(t);
    await tapText(t, Copy.confirm);
    await settle(t, 12);
    expect(find.text(Copy.verified.of(Lang.fr)), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('an expired session shows its error and tells the app',
      (t) async {
    final f = build([
      Reply(410, {
        'error': {'code': 'session_expired', 'message': 'expired'},
      }),
    ]);
    phone(t);
    await t.pumpWidget(host(f.flow));
    await settle(t);
    expect(f.errors.single.code, 'session_expired');
    expect(find.text(Copy.close.of(Lang.fr)), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a session already completed is not offered again', (t) async {
    final f = build([Reply(200, _session(status: 'completed'))]);
    phone(t);
    await t.pumpWidget(host(f.flow));
    await settle(t);
    expect(f.errors.single.code, 'session_completed');
    await t.pumpWidget(const SizedBox());
  });

  TextStyle styleOf(WidgetTester t, Copy c) =>
      t.widget<Text>(find.text(c.of(Lang.fr))).style!;

  Finder drawing(String xml) =>
      find.byWidgetPredicate((w) => w is SvgView && w.xml == xml);

  testWidgets(
      'the flow is in Figtree, titles and buttons medium, the rest regular',
      (t) async {
    final f = build([Reply(200, _session())]);
    phone(t);
    await t.pumpWidget(host(f.flow));
    await settle(t);
    const figtree = 'packages/verifner_flutter/Figtree';
    final title = styleOf(t, Copy.welcomeTitle);
    expect(title.fontFamily, figtree);
    expect(title.fontWeight, FontWeight.w500);
    expect(styleOf(t, Copy.start).fontWeight, FontWeight.w500,
        reason: 'a button');
    expect(styleOf(t, Copy.stepDoc).fontWeight, FontWeight.w500);
    expect(styleOf(t, Copy.welcomeHelp).fontWeight, FontWeight.w400);
    expect(styleOf(t, Copy.duration).fontWeight, FontWeight.w400,
        reason: 'a label');
    // Figtree is bundled in 400 and 500 only: nothing asks for more.
    for (final text in t.widgetList<Text>(find.byType(Text))) {
      expect(text.style?.fontFamily, figtree, reason: text.data);
      expect(text.style?.fontWeight, anyOf(FontWeight.w400, FontWeight.w500),
          reason: text.data);
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets("the app's fonts win, with the same weights", (t) async {
    final f = build([Reply(200, _session())],
        appearance: const Appearance(
            fontFamily: 'Inter', headingFontFamily: 'Space Grotesk'));
    phone(t);
    await t.pumpWidget(host(f.flow));
    await settle(t);
    final title = styleOf(t, Copy.welcomeTitle);
    expect(title.fontFamily, 'Space Grotesk');
    expect(title.fontWeight, FontWeight.w500);
    final help = styleOf(t, Copy.welcomeHelp);
    expect(help.fontFamily, 'Inter');
    expect(help.fontWeight, FontWeight.w400);
    expect(styleOf(t, Copy.start).fontFamily, 'Inter');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('without branding the welcome shows its illustration, bare',
      (t) async {
    final f = build([Reply(200, _session())]);
    phone(t);
    await t.pumpWidget(host(f.flow));
    await settle(t);
    final art = drawing(welcomeIllustration);
    expect(art, findsOneWidget);
    expect(find.ancestor(of: art, matching: find.byType(Illustration)),
        findsNothing,
        reason: 'no card behind it');
    expect(find.ancestor(of: art, matching: find.byType(ExcludeSemantics)),
        findsWidgets,
        reason: 'decorative');
    expect(t.getSize(art), const Size(250, 156));
    expect(drawing(mark), findsOneWidget,
        reason: 'the mark stays in « Sécurisé par VerifNer » only');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('branding keeps its logo, or its initial without one', (t) async {
    var f = build([
      Reply(200, _session(branding: {'app_name': 'Acme'})),
    ]);
    phone(t);
    await t.pumpWidget(host(f.flow));
    await settle(t);
    expect(find.text('A'), findsOneWidget);
    expect(drawing(welcomeIllustration), findsNothing);
    await t.pumpWidget(const SizedBox());

    f = build([
      Reply(
          200,
          _session(branding: {
            'app_name': 'Acme',
            'logo': 'data:image/png;base64,iVBORw0KGgo=',
          })),
    ]);
    await t.pumpWidget(host(f.flow));
    await settle(t);
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('A'), findsNothing);
    expect(drawing(welcomeIllustration), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('branding without the welcome starts on the documents',
      (t) async {
    final f = build([
      Reply(200, _session(branding: {'show_welcome': false})),
    ], documentType: null);
    phone(t);
    await t.pumpWidget(host(f.flow));
    await settle(t);
    expect(find.text(Copy.docTitle.of(Lang.fr)), findsOneWidget);
    expect(f.steps.last, FlowStep.document);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a card: document, the language switch, back', (t) async {
    final f = build([Reply(200, _session())], documentType: null);
    phone(t);
    await t.pumpWidget(host(f.flow));
    await settle(t);
    await t.tap(find.text('FR'));
    await t.pump();
    expect(find.text(Copy.welcomeTitle.of(Lang.en)), findsOneWidget);

    await tapText(t, Copy.start, Lang.en);
    expect(find.text(Copy.docTitle.of(Lang.en)), findsOneWidget);
    // Niger first: its card, its paper card, the passport.
    expect(find.text(Copy.cni.of(Lang.en)), findsOneWidget);
    expect(find.text(Copy.cniOld.of(Lang.en)), findsOneWidget);
    expect(find.text(Copy.passport.of(Lang.en)), findsOneWidget);

    await t.tap(find.bySemanticsLabel(Copy.back.of(Lang.en)));
    await settle(t);
    expect(find.text(Copy.welcomeTitle.of(Lang.en)), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the first screen offers close only when the app can take it',
      (t) async {
    final close = find.bySemanticsLabel(Copy.close.of(Lang.fr));
    final back = find.bySemanticsLabel(Copy.back.of(Lang.fr));

    final f = build([Reply(200, _session())], documentType: null);
    phone(t);
    await t.pumpWidget(host(f.flow));
    await settle(t);
    expect(find.text(Copy.welcomeTitle.of(Lang.fr)), findsOneWidget);
    expect(close, findsOneWidget, reason: 'close where later pages have back');
    await t.tap(close);
    await settle(t);
    expect(f.exits, hasLength(1));

    await tapText(t, Copy.start);
    expect(find.text(Copy.docTitle.of(Lang.fr)), findsOneWidget);
    expect(back, findsOneWidget, reason: 'the next page has back instead');
    expect(close, findsNothing);
    await t.pumpWidget(const SizedBox());

    final branded = build([
      Reply(200, _session(branding: {'show_welcome': false})),
    ], documentType: null);
    await t.pumpWidget(host(branded.flow));
    await settle(t);
    expect(find.text(Copy.docTitle.of(Lang.fr)), findsOneWidget);
    expect(close, findsOneWidget,
        reason: 'without the welcome, the documents are the first page');
    expect(back, findsNothing);
    await t.pumpWidget(const SizedBox());

    final without =
        build([Reply(200, _session())], documentType: null, exit: false);
    await t.pumpWidget(host(without.flow));
    await settle(t);
    expect(find.text(Copy.welcomeTitle.of(Lang.fr)), findsOneWidget);
    expect(close, findsNothing, reason: 'nothing to close to without onExit');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a card from the gallery asks for its back', (t) async {
    final f = build([Reply(200, _session())], documentType: DocumentType.cni);
    phone(t);
    await t.pumpWidget(host(f.flow));
    await settle(t);
    await tapText(t, Copy.start);
    // A card still asks which country's.
    expect(find.text(Copy.docTitle.of(Lang.fr)), findsOneWidget);
    await tapText(t, Copy.continueLabel);
    await tapText(t, Copy.uploadTile);
    await settle(t);
    await tapText(t, Copy.confirm);
    expect(find.text(Copy.flipTitle.of(Lang.fr)), findsOneWidget);
    expect(f.steps.last, FlowStep.prepare);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the consent links to the training note when it applies',
      (t) async {
    final f = build([Reply(200, _session(training: true))]);
    phone(t);
    await t.pumpWidget(host(f.flow));
    await settle(t);
    await tapText(t, Copy.learnMore);
    expect(f.links.opened, [Consent.trainingUrl]);
    await t.pumpWidget(const SizedBox());
  });
}
