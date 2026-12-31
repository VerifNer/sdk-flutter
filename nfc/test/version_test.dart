import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:verifner_flutter_nfc/verifner_flutter_nfc.dart';

void main() {
  test('nfcReaderVersion is the pubspec version', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version =
        RegExp(r'^version: *(\S+)', multiLine: true).firstMatch(pubspec)![1];
    expect(nfcReaderVersion, version);
  });
}
