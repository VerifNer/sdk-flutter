// From the camera plugin's frames to `CameraFrame`. The flow holds the
// phone upright (`lockCaptureOrientation(portraitUp)`), so:
// - Android streams YUV_420_888 in the sensor's orientation, unmirrored:
//   `sensorOrientation` says how far to turn it, front camera included.
// - iOS (camera_avfoundation) turns the stream upright itself and mirrors
//   the front camera's.
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';

import 'frame.dart';

/// The format the flow asks the camera to stream in.
ImageFormatGroup get streamFormat => defaultTargetPlatform == TargetPlatform.iOS
    ? ImageFormatGroup.bgra8888
    : ImageFormatGroup.yuv420;

/// [image] as a [CameraFrame], or null for a format the flow does not read.
CameraFrame? frameOf(CameraImage image, CameraDescription camera,
    {TargetPlatform? platform}) {
  final ios = (platform ?? defaultTargetPlatform) == TargetPlatform.iOS;
  final layout = switch (image.format.group) {
    ImageFormatGroup.yuv420 when image.planes.length >= 3 => PixelLayout.yuv420,
    ImageFormatGroup.bgra8888 => PixelLayout.bgra8888,
    _ => null,
  };
  if (layout == null) return null;
  return CameraFrame(
    width: image.width,
    height: image.height,
    layout: layout,
    planes: [
      for (final p in image.planes)
        FramePlane(p.bytes, p.bytesPerRow, p.bytesPerPixel ?? 1),
    ],
    quarterTurns: ios ? 0 : camera.sensorOrientation ~/ 90,
    mirrored: ios && camera.lensDirection == CameraLensDirection.front,
  );
}
