import 'package:flutter_test/flutter_test.dart';
import 'package:verifner_flutter/src/core/scratch.dart';

void main() {
  test('a failing delete never reaches the flow', () async {
    final s = Scratch((_) async => throw StateError('read-only'))
      ..keep('/cache/a.jpg');
    s.drop('/cache/a.jpg');
    s.clear();
    final t = Scratch((_) => throw StateError('sync'))..keep('/cache/b.jpg');
    t.clear();
    await Future<void>.delayed(Duration.zero);
  });

  test('the photos kept are deleted when dropped or cleared, once each', () {
    final gone = <String>[];
    final s = Scratch((p) async => gone.add(p))
      ..keep('a')
      ..keep('b')
      ..keep('c');
    expect(s.size, 3);
    s.drop('b');
    s.drop(null);
    expect(gone, ['b']);
    s.clear();
    expect(gone..sort(), ['a', 'b', 'c']);
    expect(s.size, 0);
    s.clear();
    expect(gone, hasLength(3));
  });
}
