import CoreGraphics
import Foundation
import ImageIO

/// Photo work the Dart side cannot do well: cuts a region of a photo as
/// displayed (EXIF orientation applied), scales it and writes a JPEG to the
/// app's own temporary directory. ImageIO decodes a downscaled, upright copy
/// first, so a 12 MP shot never sits whole in memory when the output is
/// small. The same code as the React Native SDK's VerifNerImage.
enum VerifNerImage {
  struct Failure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
  }

  static func outputDir() -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
      "verifner", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
  }

  /// Files from an earlier run are never needed again.
  static func clear() {
    let dir = outputDir()
    for name in (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [] {
      try? FileManager.default.removeItem(at: dir.appendingPathComponent(name))
    }
  }

  private static func source(_ path: String) throws -> (CGImageSource, Int, Int, Int) {
    let url = path.contains("://") ? URL(string: path) : URL(fileURLWithPath: path)
    guard let url, url.isFileURL,
      let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let rawW = props[kCGImagePropertyPixelWidth] as? Int,
      let rawH = props[kCGImagePropertyPixelHeight] as? Int
    else { throw Failure("cannot read the photo") }
    let orientation = (props[kCGImagePropertyOrientation] as? Int) ?? 1
    return (source, rawW, rawH, orientation)
  }

  /// The photo's size as displayed: width and height swap for orientations 5 to 8.
  static func size(_ path: String) throws -> [String: Int] {
    let (_, rawW, rawH, orientation) = try source(path)
    return [
      "width": orientation >= 5 ? rawH : rawW,
      "height": orientation >= 5 ? rawW : rawH,
    ]
  }

  static func crop(
    _ path: String, region: CGRect, outW requestedW: Int, outH requestedH: Int, quality q: Double
  ) throws -> [String: Any] {
    let outW = max(1, requestedW)
    let outH = max(1, requestedH)
    let quality = min(1, max(0.01, q))
    let (source, rawW, rawH, orientation) = try source(path)
    let shownW = CGFloat(orientation >= 5 ? rawH : rawW)
    let shownH = CGFloat(orientation >= 5 ? rawW : rawH)

    // An upright copy just large enough for the output.
    let scale = min(1, max(CGFloat(outW) / region.width, CGFloat(outH) / region.height))
    let maxPixels = max(1, Int(ceil(max(shownW, shownH) * scale)))
    let thumbOptions: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceShouldCacheImmediately: true,
      kCGImageSourceThumbnailMaxPixelSize: maxPixels,
    ]
    guard
      let upright = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary)
    else { throw Failure("cannot decode the photo") }

    let fx = CGFloat(upright.width) / shownW
    let fy = CGFloat(upright.height) / shownH
    let cut = CGRect(
      x: region.minX * fx, y: region.minY * fy, width: region.width * fx,
      height: region.height * fy
    )
    .integral
    .intersection(CGRect(x: 0, y: 0, width: upright.width, height: upright.height))
    guard !cut.isEmpty, let piece = upright.cropping(to: cut) else {
      throw Failure("empty region")
    }

    let data = try jpeg(draw: piece, width: outW, height: outH, quality: quality)
    let file = outputDir().appendingPathComponent("crop-\(UUID().uuidString).jpg")
    try data.write(to: file, options: .atomic)
    return ["path": file.path, "width": outW, "height": outH, "size": data.count]
  }

  /// A JPEG of an RGBA buffer, kept in memory: the liveness frames, a few kilobytes each.
  static func encodeJpeg(_ rgba: Data, width: Int, height: Int, quality: Double) throws -> Data {
    guard width > 0, height > 0, rgba.count >= width * height * 4,
      let provider = CGDataProvider(data: rgba as CFData),
      let image = CGImage(
        width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
        bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    else { throw Failure("bad frame") }
    return try jpeg(draw: image, width: width, height: height, quality: quality)
  }

  private static func jpeg(draw image: CGImage, width: Int, height: Int, quality: Double) throws
    -> Data
  {
    guard
      let ctx = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { throw Failure("cannot scale the photo") }
    ctx.interpolationQuality = .high
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    guard let out = ctx.makeImage() else { throw Failure("cannot scale the photo") }
    let data = NSMutableData()
    guard
      let dest = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil)
    else { throw Failure("cannot encode the photo") }
    CGImageDestinationAddImage(
      dest, out, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
    guard CGImageDestinationFinalize(dest) else { throw Failure("cannot encode the photo") }
    return data as Data
  }
}
