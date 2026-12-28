// The chip step, kept in step with the React Native SDK's nfc.test.ts (the
// helpers) and driven as a widget against a mocked native reader.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifner_flutter/src/api/types.dart';
import 'package:verifner_flutter/src/core/theme.dart';
import 'package:verifner_flutter/src/l10n/copy.dart';
import 'package:verifner_flutter/src/native/image_ops.dart';
import 'package:verifner_flutter/src/native/system.dart';
import 'package:verifner_flutter/src/nfc/chip_reader.dart';
import 'package:verifner_flutter/src/nfc/mrz_key.dart';
import 'package:verifner_flutter/src/ui/chip_step.dart';
import 'package:verifner_flutter/src/ui/kit.dart';

// The ICAO 9303 specimen: no real document.
final _key = MrzKey(
    documentNumber: 'L898902C3', dateOfBirth: '740812', dateOfExpiry: '120415');

final class _NoOps implements ImageOps {
  @override
  Future<Cropped> crop(String p, Rect r, Size o, double q) =>
      throw UnimplementedError();
  @override
  Future<Size> size(String path) => throw UnimplementedError();
  @override
  Future<Uint8List> encodeJpeg(Uint8List r, int w, int h, double q) =>
      throw UnimplementedError();
  @override
  Future<void> discard(String path) async {}
}

final class _Links implements SystemLinks {
  int nfc = 0;
  @override
  Future<bool> openAppSettings() async => true;
  @override
  Future<bool> openNfcSettings() async {
    nfc++;
    return true;
  }

  @override
  Future<bool> openUrl(String url) async => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('helpers', () {
    test('progress is mostly the portrait, and only moves forward', () {
      final steps = [
        chipProgress(null),
        chipProgress(const ChipReadProgress(ChipReadStep.waiting, 0)),
        chipProgress(const ChipReadProgress(ChipReadStep.access, 1)),
        chipProgress(const ChipReadProgress(ChipReadStep.sod, 1)),
        chipProgress(const ChipReadProgress(ChipReadStep.dg1, 1)),
        chipProgress(const ChipReadProgress(ChipReadStep.dg2, 0.5)),
        chipProgress(const ChipReadProgress(ChipReadStep.done, 1)),
      ];
      expect(steps, [...steps]..sort());
      expect(steps.first, 0);
      expect(steps.last, 1);
      expect(steps[5], closeTo(0.6, 1e-9));
    });

    test('only a refused key sends the person back to the form', () {
      expect(chipFailure(ChipReadError.accessDenied),
          (text: Copy.chipDenied, askKey: true));
      expect(chipFailure(ChipReadError.tagLost),
          (text: Copy.chipLost, askKey: false));
      expect(chipFailure(ChipReadError.cancelled), (text: null, askKey: false));
      expect(chipFailure(ChipReadError.failed).text, Copy.chipFailed);
    });
  });

  group('widget', () {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    void native(Object? Function(MethodCall call) answer) {
      messenger.setMockMethodCallHandler(
          ChipReader.methods, (call) async => answer(call));
      // The progress events: none, but the channel is there as on a phone.
      messenger.setMockStreamHandler(
          ChipReader.events, MockStreamHandler.inline(onListen: (_, __) {}));
    }

    tearDown(() {
      messenger.setMockMethodCallHandler(ChipReader.methods, null);
      messenger.setMockStreamHandler(ChipReader.events, null);
    });

    ({Widget widget, List<String> events, _Links links}) step({
      required bool required,
      MrzKey? found,
    }) {
      final events = <String>[];
      final links = _Links();
      final widget = Directionality(
        textDirection: TextDirection.ltr,
        child: FlowScope(
          palette: palette(ThemeChoice.light, systemDark: false),
          lang: Lang.fr,
          ops: _NoOps(),
          links: links,
          child: ChipStep(
            share: 60,
            photo: const ImageFile('/shot.jpg'),
            passport: true,
            required: required,
            findKey: (_) async => found,
            onDone: (c) => events.add('done ${c.dg1}'),
            onSkip: () => events.add('skip'),
            onExit: () => events.add('exit'),
          ),
        ),
      );
      return (widget: widget, events: events, links: links);
    }

    Future<void> settle(WidgetTester t) async {
      for (var i = 0; i < 4; i++) {
        await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)));
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    void phone(WidgetTester t) {
      t.view.physicalSize = const Size(1200, 2700);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
    }

    testWidgets('optional, and no reader: skipped without a word', (t) async {
      native((_) => 'unavailable');
      final s = step(required: false);
      await t.pumpWidget(s.widget);
      await settle(t);
      expect(s.events, ['skip']);
    });

    testWidgets('required, and no reader: says so, and only lets go',
        (t) async {
      native((_) => 'unavailable');
      final s = step(required: true);
      phone(t);
      await t.pumpWidget(s.widget);
      await settle(t);
      expect(find.text(Copy.nfcBlockedTitle.of(Lang.fr)), findsOneWidget);
      expect(find.text(Copy.chipSkip.of(Lang.fr)), findsNothing);
      await t.tap(find.text(Copy.close.of(Lang.fr)));
      expect(s.events, ['exit']);
    });

    testWidgets('NFC off: a way to the settings', (t) async {
      native((_) => 'disabled');
      final s = step(required: false);
      phone(t);
      await t.pumpWidget(s.widget);
      await settle(t);
      await t.tap(find.text(Copy.nfcOpenSettings.of(Lang.fr)));
      await settle(t);
      expect(s.links.nfc, 1);
    });

    testWidgets('the key read from the photo, then the chip', (t) async {
      native((call) => switch (call.method) {
            'availability' => 'ready',
            'read' => {
                'sod': Uint8List.fromList([1, 2, 3]),
                'dg1': Uint8List.fromList([4, 5]),
              },
            _ => null,
          });
      final s = step(required: false, found: _key);
      phone(t);
      await t.pumpWidget(s.widget);
      await settle(t);
      await t.tap(find.text(Copy.chipStart.of(Lang.fr)));
      await settle(t);
      expect(s.events, ['done BAU=']);
    });

    testWidgets('a refused key goes back to the form, with why', (t) async {
      native((call) => call.method == 'availability'
          ? 'ready'
          : throw PlatformException(code: 'accessDenied'));
      final s = step(required: false, found: _key);
      phone(t);
      await t.pumpWidget(s.widget);
      await settle(t);
      await t.tap(find.text(Copy.chipStart.of(Lang.fr)));
      await settle(t);
      expect(find.text(Copy.chipKeyTitle.of(Lang.fr)), findsOneWidget);
      expect(find.text(Copy.chipDenied.of(Lang.fr)), findsOneWidget);
    });

    testWidgets('no key in the photo: the form refuses a bad date', (t) async {
      native((_) => 'ready');
      final s = step(required: false);
      phone(t);
      await t.pumpWidget(s.widget);
      await settle(t);
      expect(find.text(Copy.chipKeyTitle.of(Lang.fr)), findsOneWidget);
      await t.tap(find.text(Copy.chipContinue.of(Lang.fr)));
      await t.pump();
      expect(find.text(Copy.chipKeyBad.of(Lang.fr)), findsOneWidget);
    });

    testWidgets('three failures offer to go on without the chip', (t) async {
      native((call) => call.method == 'availability'
          ? 'ready'
          : throw PlatformException(code: 'tagLost'));
      final s = step(required: false, found: _key);
      phone(t);
      await t.pumpWidget(s.widget);
      await settle(t);
      await t.tap(find.text(Copy.chipStart.of(Lang.fr)));
      await settle(t);
      for (var i = 0; i < 2; i++) {
        await t.tap(find.text(Copy.retry.of(Lang.fr)));
        await settle(t);
      }
      expect(find.text(Copy.chipGiveUp.of(Lang.fr)), findsOneWidget);
    });
  });
}
