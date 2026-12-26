import 'dart:typed_data';

import 'package:flutter_litert/flutter_litert.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:litert_test/models/model_config.dart';
import 'package:litert_test/services/yuv_preprocessor.dart';

void main() {
  test('converts an NV21 frame to normalized NHWC input', () {
    final frame = CameraFrame(
      bytes: Uint8List.fromList([235, 235, 235, 235, 128, 128]),
      width: 2,
      height: 2,
      strideCols: 2,
      conversion: CameraFrameConversion.yuv2bgrNv21,
    );
    const config = ModelConfig(
      modelPath: 'model.tflite',
      displayName: 'model.tflite',
      inputWidth: 2,
      inputHeight: 2,
      inputLayout: ModelInputLayout.nhwc,
    );

    final result = YuvPreprocessor.preprocess(
      frame,
      config,
      NormalizationPreset.zeroToOne,
    );

    expect(result.sourceWidth, 2);
    expect(result.sourceHeight, 2);
    expect(result.input, hasLength(12));
    for (final value in result.input) {
      expect(value, closeTo(1, 1e-6));
    }
  });

  test('writes NCHW input in channel-major order', () {
    final frame = CameraFrame(
      bytes: Uint8List.fromList([235, 235, 235, 235, 128, 128]),
      width: 2,
      height: 2,
      strideCols: 2,
      conversion: CameraFrameConversion.yuv2bgrNv21,
    );
    const config = ModelConfig(
      modelPath: 'model.tflite',
      displayName: 'model.tflite',
      inputWidth: 2,
      inputHeight: 2,
      inputLayout: ModelInputLayout.nchw,
    );

    final result = YuvPreprocessor.preprocess(
      frame,
      config,
      NormalizationPreset.zeroToOne,
    );

    expect(result.input.sublist(0, 4), everyElement(closeTo(1, 1e-6)));
    expect(result.input.sublist(4, 8), everyElement(closeTo(1, 1e-6)));
    expect(result.input.sublist(8, 12), everyElement(closeTo(1, 1e-6)));
  });
}
