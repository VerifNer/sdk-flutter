import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifner_flutter/src/core/flow.dart';
import 'package:verifner_flutter/src/nfc/chip_data.dart';
import 'package:verifner_flutter/src/nfc/chip_reader.dart';
import 'package:verifner_flutter/src/nfc/mrz_key.dart';

final key = MrzKey(
    documentNumber: 'L898902C3', dateOfBirth: '740812', dateOfExpiry: '120415');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const reader = ChipReader();
  late List<MethodCall> calls;

  void native(Object? Function(MethodCall call) answer) {
    calls = [];
    messenger.setMockMethodCallHandler(ChipReader.methods, (call) async {
      calls.add(call);
      return answer(call);
    });
  }

  tearDown(() {
    messenger.setMockMethodCallHandler(ChipReader.methods, null);
    messenger.setMockStreamHandler(ChipReader.events, null);
  });

  test('availability: what the phone says, unavailable without the reader',
      () async {
    native((_) => 'ready');
    expect(await reader.availability(), NfcState.ready);
    native((_) => 'disabled');
    expect(await reader.availability(), NfcState.disabled);
    native((_) => 'something new');
    expect(await reader.availability(), NfcState.unavailable);
    messenger.setMockMethodCallHandler(ChipReader.methods, null);
    expect(await reader.availability(), NfcState.unavailable,
        reason: 'no native side at all');
  });

  test('a reading sends the key and returns the files in base64', () async {
    native((_) => {
          'sod': Uint8List.fromList([1, 2, 3]),
          'dg1': Uint8List.fromList([4, 5]),
          'dg2': Uint8List.fromList([6]),
          'accessProtocol': 'PACE',
        });
    final chip = await reader.read(key);
    expect(calls.single.method, 'read');
    expect(calls.single.arguments, {
      'documentNumber': 'L898902C3',
      'dateOfBirth': '740812',
      'dateOfExpiry': '120415',
      'readPortrait': true,
    });
    expect(chip.sod, 'AQID');
    expect(chip.dg1, 'BAU=');
    expect(chip.dg2, 'Bg==');
    expect(chip.accessProtocol, AccessProtocol.pace);
    expect(chip.toString(), isNot(contains('AQID')), reason: 'never the files');
  });

  test('without the portrait, and with an unknown protocol', () async {
    native((_) => {
          'sod': Uint8List(1),
          'dg1': Uint8List(1),
          'dg2': null,
          'accessProtocol': null,
        });
    final chip = await reader.read(key, readPortrait: false);
    expect((calls.single.arguments as Map)['readPortrait'], isFalse);
    expect(chip.dg2, isNull);
    expect(chip.accessProtocol, isNull);
    expect(chip.toJson().keys, ['sod', 'dg1']);
  });

  test('native errors become ChipReadErrors; unknown codes are failed',
      () async {
    for (final e in ChipReadError.values) {
      native((_) => throw PlatformException(code: e.name, message: 'x'));
      await expectLater(reader.read(key),
          throwsA(isA<ChipReadException>().having((x) => x.error, 'error', e)));
    }
    native((_) => throw PlatformException(code: 'weird'));
    await expectLater(
        reader.read(key),
        throwsA(isA<ChipReadException>()
            .having((x) => x.error, 'error', ChipReadError.failed)));
    native((_) => {'dg1': Uint8List(1)});
    await expectLater(
        reader.read(key),
        throwsA(isA<ChipReadException>()
            .having((x) => x.error, 'error', ChipReadError.failed)),
        reason: 'no EF.SOD');
    messenger.setMockMethodCallHandler(ChipReader.methods, null);
    await expectLater(
        reader.read(key),
        throwsA(isA<ChipReadException>()
            .having((x) => x.error, 'error', ChipReadError.unavailable)));
  });

  test('progress is reported while reading, then the stream is closed',
      () async {
    var listening = false;
    messenger.setMockStreamHandler(
      ChipReader.events,
      MockStreamHandler.inline(
        onListen: (_, sink) {
          listening = true;
          sink.success({'step': 'access', 'fraction': 1});
          sink.success({'step': 'dg2', 'fraction': 0.5});
          sink.success({'step': 'new', 'fraction': 'x'});
        },
        onCancel: (_) => listening = false,
      ),
    );
    native((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      return {'sod': Uint8List(1), 'dg1': Uint8List(1)};
    });
    final seen = <(ChipReadStep, double)>[];
    await reader.read(key, onProgress: (p) => seen.add((p.step, p.fraction)));
    expect(seen, [
      (ChipReadStep.access, 1.0),
      (ChipReadStep.dg2, 0.5),
      (ChipReadStep.waiting, 0.0),
    ]);
    expect(listening, isFalse);
  });

  test('cancel asks the native side, and is quiet without one', () async {
    native((_) => null);
    await reader.cancel();
    expect(calls.single.method, 'cancel');
    messenger.setMockMethodCallHandler(ChipReader.methods, null);
    await reader.cancel();
  });
}
