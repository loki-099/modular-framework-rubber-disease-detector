import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_litert/flutter_litert.dart';
import 'package:image_picker/image_picker.dart';

Future<CameraFrame> cameraFrameFromImageFile(XFile file) async {
  return cameraFrameFromImageBytes(await file.readAsBytes());
}

Future<CameraFrame> cameraFrameFromImageBytes(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frameInfo = await codec.getNextFrame();
  final image = frameInfo.image;
  try {
    final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (byteData == null) {
      throw StateError('Could not decode the selected image.');
    }
    final rgba = byteData.buffer.asUint8List(
      byteData.offsetInBytes,
      byteData.lengthInBytes,
    );
    return CameraFrame(
      bytes: Uint8List.fromList(rgba),
      width: image.width,
      height: image.height,
      strideCols: image.width,
      conversion: CameraFrameConversion.rgba2bgr,
    );
  } finally {
    image.dispose();
    codec.dispose();
  }
}
