import 'dart:typed_data';

import 'package:flutter_litert/flutter_litert.dart';

import '../models/model_config.dart';

class PreprocessedFrame {
  const PreprocessedFrame({
    required this.input,
    required this.letterbox,
    required this.sourceWidth,
    required this.sourceHeight,
  });

  final Float32List input;
  final LetterboxParams letterbox;
  final int sourceWidth;
  final int sourceHeight;
}

class YuvPreprocessor {
  const YuvPreprocessor._();

  static PreprocessedFrame preprocess(
    CameraFrame frame,
    ModelConfig config,
    NormalizationPreset normalization,
  ) {
    final rgb = _toRgb(frame);
    final letterbox = computeLetterboxParams(
      srcWidth: rgb.width,
      srcHeight: rgb.height,
      targetWidth: config.inputWidth,
      targetHeight: config.inputHeight,
    );
    final input = _letterbox(
      rgb,
      letterbox,
      config.inputWidth,
      config.inputHeight,
      config.inputLayout,
      normalization,
    );
    return PreprocessedFrame(
      input: input,
      letterbox: letterbox,
      sourceWidth: rgb.width,
      sourceHeight: rgb.height,
    );
  }

  static Float32List _letterbox(
    _RgbImage image,
    LetterboxParams params,
    int targetWidth,
    int targetHeight,
    ModelInputLayout layout,
    NormalizationPreset normalization,
  ) {
    final pixelCount = targetWidth * targetHeight;
    final output = Float32List(pixelCount * 3);
    final padValue = _normalizeChannel(114, 0, normalization);
    for (var i = 0; i < output.length; i++) {
      output[i] = padValue;
    }

    final scale = params.scale;
    for (var y = 0; y < targetHeight; y++) {
      final sourceY = (y + 0.5 - params.padTop) / scale - 0.5;
      if (sourceY < 0 || sourceY > image.height - 1) continue;
      final y0 = sourceY.floor();
      final y1 = (y0 + 1).clamp(0, image.height - 1);
      final wy = sourceY - y0;

      for (var x = 0; x < targetWidth; x++) {
        final sourceX = (x + 0.5 - params.padLeft) / scale - 0.5;
        if (sourceX < 0 || sourceX > image.width - 1) continue;
        final x0 = sourceX.floor();
        final x1 = (x0 + 1).clamp(0, image.width - 1);
        final wx = sourceX - x0;

        final topLeft = (y0 * image.width + x0) * 3;
        final topRight = (y0 * image.width + x1) * 3;
        final bottomLeft = (y1 * image.width + x0) * 3;
        final bottomRight = (y1 * image.width + x1) * 3;

        for (var channel = 0; channel < 3; channel++) {
          final top =
              image.rgb[topLeft + channel] * (1 - wx) +
              image.rgb[topRight + channel] * wx;
          final bottom =
              image.rgb[bottomLeft + channel] * (1 - wx) +
              image.rgb[bottomRight + channel] * wx;
          final value = top * (1 - wy) + bottom * wy;
          final normalized = _normalizeChannel(value, channel, normalization);
          if (layout == ModelInputLayout.nhwc) {
            output[(y * targetWidth + x) * 3 + channel] = normalized;
          } else {
            output[channel * pixelCount + y * targetWidth + x] = normalized;
          }
        }
      }
    }
    return output;
  }

  static double _normalizeChannel(
    double value,
    int channel,
    NormalizationPreset preset,
  ) {
    final unit = value / 255.0;
    switch (preset) {
      case NormalizationPreset.zeroToOne:
        return unit;
      case NormalizationPreset.minusOneToOne:
        return unit * 2.0 - 1.0;
      case NormalizationPreset.imagenet:
        const means = [0.485, 0.456, 0.406];
        const stds = [0.229, 0.224, 0.225];
        return (unit - means[channel]) / stds[channel];
    }
  }

  static _RgbImage _toRgb(CameraFrame frame) {
    final width = frame.width;
    final height = frame.height;
    final rotation = frame.rotation;
    final swap =
        rotation == CameraFrameRotation.cw90 ||
        rotation == CameraFrameRotation.cw270;
    final outWidth = swap ? height : width;
    final outHeight = swap ? width : height;
    final rgb = Uint8List(outWidth * outHeight * 3);

    final ySize = width * height;
    final uvWidth = width ~/ 2;
    final uvHeight = height ~/ 2;
    final uvSize = uvWidth * uvHeight;
    final bytes = frame.bytes;

    for (var oy = 0; oy < outHeight; oy++) {
      for (var ox = 0; ox < outWidth; ox++) {
        final (sx, sy) = _sourcePoint(ox, oy, width, height, rotation);
        if (sx < 0 || sx >= width || sy < 0 || sy >= height) continue;
        final out = (oy * outWidth + ox) * 3;
        switch (frame.conversion) {
          case CameraFrameConversion.yuv2bgrNv12:
          case CameraFrameConversion.yuv2bgrNv21:
          case CameraFrameConversion.yuv2bgrI420:
            final y = bytes[sy * width + sx];
            final (u, v) = _chroma(
              bytes,
              sx,
              sy,
              width,
              ySize,
              uvWidth,
              uvSize,
              frame.conversion,
            );
            final (r, g, b) = _yuvToRgb(y, u, v);
            rgb[out] = r;
            rgb[out + 1] = g;
            rgb[out + 2] = b;
          case CameraFrameConversion.bgra2bgr:
          case CameraFrameConversion.rgba2bgr:
            final index = (sy * frame.strideCols + sx) * 4;
            final isBgra = frame.conversion == CameraFrameConversion.bgra2bgr;
            rgb[out] = isBgra ? bytes[index + 2] : bytes[index];
            rgb[out + 1] = bytes[index + 1];
            rgb[out + 2] = isBgra ? bytes[index] : bytes[index + 2];
        }
      }
    }
    return _RgbImage(rgb, outWidth, outHeight);
  }

  static (int, int) _sourcePoint(
    int ox,
    int oy,
    int width,
    int height,
    CameraFrameRotation? rotation,
  ) {
    switch (rotation) {
      case CameraFrameRotation.cw90:
        return (oy, height - 1 - ox);
      case CameraFrameRotation.cw180:
        return (width - 1 - ox, height - 1 - oy);
      case CameraFrameRotation.cw270:
        return (width - 1 - oy, ox);
      case null:
        return (ox, oy);
    }
  }

  static (int, int) _chroma(
    Uint8List bytes,
    int x,
    int y,
    int width,
    int ySize,
    int uvWidth,
    int uvSize,
    CameraFrameConversion conversion,
  ) {
    final cx = x ~/ 2;
    final cy = y ~/ 2;
    if (conversion == CameraFrameConversion.yuv2bgrI420) {
      final index = ySize + cy * uvWidth + cx;
      return (bytes[index], bytes[index + uvSize]);
    }
    final index = ySize + cy * width + cx * 2;
    if (conversion == CameraFrameConversion.yuv2bgrNv12) {
      return (bytes[index], bytes[index + 1]);
    }
    return (bytes[index + 1], bytes[index]);
  }

  static (int, int, int) _yuvToRgb(int y, int u, int v) {
    final c = y - 16;
    final d = u - 128;
    final e = v - 128;
    final r = (298 * c + 409 * e + 128) >> 8;
    final g = (298 * c - 100 * d - 208 * e + 128) >> 8;
    final b = (298 * c + 516 * d + 128) >> 8;
    return (r.clamp(0, 255), g.clamp(0, 255), b.clamp(0, 255));
  }
}

class _RgbImage {
  const _RgbImage(this.rgb, this.width, this.height);

  final Uint8List rgb;
  final int width;
  final int height;
}
