import 'package:flutter_test/flutter_test.dart';
import 'package:verifner_flutter/verifner_flutter.dart';

// The ICAO 9303 specimens: no real document.
const td3 = [
  'P<UTOERIKSSON<<ANNA<MARIA<<<<<<<<<<<<<<<<<<<',
  'L898902C36UTO7408122F1204159ZE184226B<<<<<10',
];
const td1 = [
  'I<UTOD231458907<<<<<<<<<<<<<<<',
  '7408122F1204159UTO<<<<<<<<<<<6',
  'ERIKSSON<<ANNA<MARIA<<<<<<<<<<',
];

void main() {
  test('from a passport (TD3)', () {
    expect(
      MrzKey.fromMrz(td3),
      MrzKey(
          documentNumber: 'L898902C3',
          dateOfBirth: '740812',
          dateOfExpiry: '120415'),
    );
  });

  test('from an ID card (TD1)', () {
    expect(
      MrzKey.fromMrz(td1),
      MrzKey(
          documentNumber: 'D23145890',
          dateOfBirth: '740812',
          dateOfExpiry: '120415'),
    );
  });

  test('from an ID card with a long document number', () {
    final k = MrzKey.fromMrz(const [
      'I<UTO987654321<012345679<<<<<<',
      '9001011F3501014UTO<<<<<<<<<<<0',
      'SPECIMEN<<TEST<<<<<<<<<<<<<<<<',
    ]);
    expect(k.documentNumber, '98765432101234567');
  });

  test('other shapes and dates not in YYMMDD are refused', () {
    expect(() => MrzKey.fromMrz(const ['too short']), throwsArgumentError);
    expect(
      () => MrzKey(
          documentNumber: 'L898902C3',
          dateOfBirth: '1974-08-12',
          dateOfExpiry: '120415'),
      throwsArgumentError,
    );
  });

  test('never prints its values', () {
    expect(MrzKey.fromMrz(td3).toString(), isNot(contains('L898902C3')));
    expect(const ChipData(sod: 'AQID', dg1: 'BAU=').toString(),
        isNot(contains('AQID')));
  });
}
