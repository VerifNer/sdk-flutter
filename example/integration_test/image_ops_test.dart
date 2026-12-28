// The native crop and encoder, on a device or simulator:
//   cd example && flutter test integration_test
// Kept in step with the React Native SDK's crop harness.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:verifner_flutter/src/native/image_ops.dart';

const red = (220, 30, 30), green = (30, 200, 30);
const blue = (30, 30, 220), yellow = (230, 220, 30);

Future<String> fixture(String name) async {
  final data = await rootBundle.load('integration_test/fixtures/$name');
  final f = File('${Directory.systemTemp.path}/fixture-$name');
  await f.writeAsBytes(data.buffer.asUint8List());
  return f.path;
}

Future<(ui.Image, ByteData)> decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final img = (await codec.getNextFrame()).image;
  return (img, (await img.toByteData())!);
}

(int, int, int) at(ByteData px, int width, int x, int y) {
  final i = (y * width + x) * 4;
  return (px.getUint8(i), px.getUint8(i + 1), px.getUint8(i + 2));
}

bool near((int, int, int) a, (int, int, int) b) =>
    (a.$1 - b.$1).abs() < 25 &&
    (a.$2 - b.$2).abs() < 25 &&
    (a.$3 - b.$3).abs() < 25;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const ops = ChannelImageOps();

  for (var o = 1; o <= 8; o++) {
    testWidgets('orientation $o: cut and turned as displayed', (_) async {
      final path = await fixture('o$o.jpg');
      expect(await ops.size(path), const ui.Size(240, 160));

      // The whole photo, halved: the four quadrants where they show.
      final whole = await ops.crop(path, const ui.Rect.fromLTWH(0, 0, 240, 160),
          const ui.Size(120, 80), 0.9);
      expect([whole.width, whole.height], [120, 80]);
      expect(whole.path, contains('verifner'), reason: 'the private cache');
      final (img, px) = await decode(await File(whole.path).readAsBytes());
      expect([img.width, img.height], [120, 80]);
      expect(near(at(px, 120, 30, 20), red), isTrue, reason: 'top left');
      expect(near(at(px, 120, 90, 20), green), isTrue, reason: 'top right');
      expect(near(at(px, 120, 30, 60), blue), isTrue, reason: 'bottom left');
      expect(near(at(px, 120, 90, 60), yellow), isTrue, reason: 'bottom right');

      // The right half only: green above yellow, nothing else.
      final right = await ops.crop(path,
          const ui.Rect.fromLTWH(120, 0, 120, 160), const ui.Size(60, 80), 0.9);
      final (_, rp) = await decode(await File(right.path).readAsBytes());
      expect(near(at(rp, 60, 5, 5), green), isTrue);
      expect(near(at(rp, 60, 5, 75), yellow), isTrue);
      // Its right edge too: nothing of the left half came in.
      expect(near(at(rp, 60, 55, 20), green), isTrue);
      expect(near(at(rp, 60, 55, 60), yellow), isTrue);

      await ops.discard(whole.path);
      await ops.discard(right.path);
      expect(File(whole.path).existsSync(), isFalse);
    });
  }

  testWidgets('a camera-sized shot is scaled to the upload edge', (_) async {
    final path = await fixture('big6.jpg');
    expect(await ops.size(path), const ui.Size(4000, 3000));
    final r = await ops.crop(path, const ui.Rect.fromLTWH(0, 0, 4000, 3000),
        const ui.Size(1600, 1200), 0.85);
    final (img, px) = await decode(await File(r.path).readAsBytes());
    expect([img.width, img.height], [1600, 1200]);
    expect(near(at(px, 1600, 400, 300), red), isTrue);
    expect(near(at(px, 1600, 1200, 900), yellow), isTrue);
    expect(r.bytes, File(r.path).lengthSync());
    await ops.discard(r.path);
  });

  testWidgets('an RGBA frame becomes a JPEG in memory', (_) async {
    const w = 32, h = 16;
    final rgba = Uint8List(w * h * 4);
    for (var i = 0; i < w * h; i++) {
      final left = (i % w) < w / 2;
      rgba.setAll(i * 4, left ? [220, 30, 30, 255] : [30, 30, 220, 255]);
    }
    final jpeg = await ops.encodeJpeg(rgba, w, h, 0.7);
    expect(jpeg.sublist(0, 2), [0xff, 0xd8], reason: 'a JPEG');
    final (img, px) = await decode(jpeg);
    expect([img.width, img.height], [w, h]);
    expect(near(at(px, w, 4, 8), red), isTrue, reason: 'channels in order');
    expect(near(at(px, w, 28, 8), blue), isTrue);
  });

  testWidgets('what cannot be read fails cleanly', (_) async {
    final bad = File('${Directory.systemTemp.path}/not-an-image.jpg')
      ..writeAsStringSync('<html>');
    await expectLater(ops.size(bad.path), throwsA(isA<PlatformException>()));
    await expectLater(
        ops.crop(bad.path, const ui.Rect.fromLTWH(0, 0, 1, 1),
            const ui.Size(1, 1), 0.9),
        throwsA(isA<PlatformException>()));
    await expectLater(ops.encodeJpeg(Uint8List(3), 2, 2, 0.7),
        throwsA(isA<PlatformException>()));
  });
}
