import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:verifner_flutter/verifner_flutter.dart';

void main() {
  test('sdkVersion matches pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version =
        RegExp(r'^version:\s*(\S+)', multiLine: true).firstMatch(pubspec)![1];
    expect(sdkVersion, version);
  });

  test('the changelog has an entry for this version', () {
    expect(
        File('CHANGELOG.md').readAsStringSync(), contains('## [$sdkVersion]'));
  });
}
