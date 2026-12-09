import 'dart:typed_data';

import 'package:camera/camera.dart' show XFile;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:the_vault/browser_frame_stub.dart'
    if (dart.library.js_interop) 'package:the_vault/browser_frame_web.dart';
import 'package:the_vault/frame_encoder.dart';

void main() {
  test('browser capture sends a bounded JPEG in sensor coordinates', () async {
    final fixture = image.Image(width: 800, height: 500);
    image.fill(fixture, color: image.ColorRgb8(0, 0, 255));
    image.fillRect(
      fixture,
      x1: 0,
      y1: 0,
      x2: 399,
      y2: 499,
      color: image.ColorRgb8(255, 0, 0),
    );
    for (final mirrored in [false, true]) {
      final still = XFile.fromData(
        image.encodeJpg(fixture),
        mimeType: 'image/jpeg',
      );
      final jpeg = await encodeBrowserFrame(still.path, mirrored: mirrored);
      expect(jpeg.length + 12, lessThanOrEqualTo(300000));
      final decoded = image.decodeJpg(jpeg)!;
      expect([decoded.width, decoded.height], [640, 400]);
      final left = decoded.getPixel(50, 50);
      final right = decoded.getPixel(550, 50);
      expect(left.r > left.b, !mirrored);
      expect(right.r > right.b, mirrored);
    }
  }, skip: !kIsWeb);

  test('native and web frames use the same big-endian wire header', () {
    final jpeg = Uint8List.fromList([0xff, 0xd8, 0xff, 0xd9]);
    final bytes = framePacket(0x12345678, 0x01aba2345678, jpeg);
    expect(bytes, [
      0x12,
      0x34,
      0x56,
      0x78,
      0x00,
      0x00,
      0x01,
      0xab,
      0xa2,
      0x34,
      0x56,
      0x78,
      ...jpeg,
    ]);
  });

  test('YUV conversion honors padded rows and portrait sensor rotation', () {
    final jpeg = encodeFrame({
      'width': 4,
      'height': 2,
      'planes': [
        Uint8List.fromList([
          120,
          120,
          120,
          120,
          0,
          0,
          120,
          120,
          120,
          120,
          0,
          0,
        ]),
        Uint8List.fromList([128, 0, 128, 0]),
        Uint8List.fromList([128, 0, 128, 0]),
      ],
      'strides': [6, 4, 4],
      'pixels': [1, 2, 2],
      'rotation': 90,
    });
    final decoded = image.decodeJpg(jpeg)!;
    expect(decoded.width, 2);
    expect(decoded.height, 4);
    expect(decoded.getPixel(0, 0).r, closeTo(120, 3));
    expect(decoded.getPixel(0, 0).g, closeTo(120, 3));
    expect(decoded.getPixel(0, 0).b, closeTo(120, 3));
  });
}
