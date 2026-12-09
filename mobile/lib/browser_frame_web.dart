import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:web/web.dart' as web;

Future<Uint8List> encodeBrowserFrame(
  String url, {
  required bool mirrored,
}) async {
  // camera_web returns a fresh object URL for each picture and mirrors selfies.
  final picture = web.HTMLImageElement()..src = url;
  try {
    await picture.decode().toDart;
    final scale = math.min(
      1.0,
      640 / math.max(picture.naturalWidth, picture.naturalHeight),
    );
    final canvas = web.HTMLCanvasElement()
      ..width = (picture.naturalWidth * scale).round()
      ..height = (picture.naturalHeight * scale).round();
    final context = canvas.context2D;
    if (mirrored) {
      context.translate(canvas.width, 0);
      context.scale(-1, 1);
    }
    context.drawImage(picture, 0, 0, canvas.width, canvas.height);
    final encoded = Completer<web.Blob>();
    canvas.toBlob(
      ((web.Blob? blob) {
        if (blob == null) {
          encoded.completeError(
            StateError('Could not encode the camera frame.'),
          );
        } else {
          encoded.complete(blob);
        }
      }).toJS,
      'image/jpeg',
      0.7.toJS,
    );
    final blob = await encoded.future;
    return (await blob.arrayBuffer().toDart).toDart.asUint8List();
  } finally {
    web.URL.revokeObjectURL(url);
  }
}
