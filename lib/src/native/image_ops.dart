// The photo work done natively (android/…/VerifNerImage.kt,
// ios/Classes/VerifNerImage.swift): cropping and scaling a camera shot as
// displayed, EXIF orientation applied, and encoding small JPEGs. Dart has no
// fast JPEG codec, and a 12 MP shot must never sit whole in memory.
import 'dart:io';

import 'package:flutter/services.dart';

/// A JPEG written by [ImageOps.crop], in the app's private cache.
final class Cropped {
  /// A JPEG written by [ImageOps.crop].
  const Cropped(this.path, this.width, this.height, this.bytes);

  /// Its path on the device.
  final String path;

  /// In pixels.
  final int width;

  /// In pixels.
  final int height;

  /// Its size on disk.
  final int bytes;
}

/// What the capture flow needs from the native side; a fake in tests.
abstract interface class ImageOps {
  /// [region] of the photo at [path] as displayed, scaled to [output], as a
  /// JPEG at [quality] (0 to 1).
  Future<Cropped> crop(String path, Rect region, Size output, double quality);

  /// The size of the photo at [path] as displayed (EXIF rotation applied).
  Future<Size> size(String path);

  /// A JPEG of an RGBA buffer, in memory.
  Future<Uint8List> encodeJpeg(
      Uint8List rgba, int width, int height, double quality);

  /// Deletes a file the flow made. Never fails.
  Future<void> discard(String path);
}

/// The native implementation, over the package's method channel.
final class ChannelImageOps implements ImageOps {
  /// The native implementation.
  const ChannelImageOps();

  static const _channel = MethodChannel('com.verifner.flutter/image');

  @override
  Future<Cropped> crop(
      String path, Rect region, Size output, double quality) async {
    final r = await _channel.invokeMapMethod<String, Object?>('crop', {
      'path': path,
      'x': region.left,
      'y': region.top,
      'width': region.width,
      'height': region.height,
      'outWidth': output.width.round(),
      'outHeight': output.height.round(),
      'quality': quality,
    });
    final out = r?['path'];
    if (out is! String) throw StateError('crop returned no file');
    return Cropped(
      out,
      (r!['width']! as num).toInt(),
      (r['height']! as num).toInt(),
      (r['size']! as num).toInt(),
    );
  }

  @override
  Future<Size> size(String path) async {
    final r =
        await _channel.invokeMapMethod<String, Object?>('size', {'path': path});
    return Size(
        (r!['width']! as num).toDouble(), (r['height']! as num).toDouble());
  }

  @override
  Future<Uint8List> encodeJpeg(
      Uint8List rgba, int width, int height, double quality) async {
    final r = await _channel.invokeMethod<Uint8List>('encodeJpeg', {
      'rgba': rgba,
      'width': width,
      'height': height,
      'quality': quality,
    });
    if (r == null) throw StateError('encodeJpeg returned nothing');
    return r;
  }

  @override
  Future<void> discard(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException {
      // Already gone, or never written: nothing to do.
    }
  }
}
