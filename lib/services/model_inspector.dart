import 'dart:io';

import 'package:flutter_litert/flutter_litert.dart';

import '../models/model_config.dart';
import 'model_metadata.dart';

class ModelInspector {
  const ModelInspector._();

  static Future<ModelConfig> inspect({
    required String modelPath,
    required String displayName,
    String? labelsPath,
    List<String> labels = const [],
  }) async {
    final file = File(modelPath);
    final metadata = ModelMetadata.fromBytes(await file.readAsBytes());
    final options = InterpreterOptions()..threads = 2;
    final interpreter = Interpreter.fromFile(file, options: options);
    try {
      final input = interpreter.getInputTensor(0);
      final output = interpreter.getOutputTensor(0);
      final inputShape = input.shape;
      final outputShape = output.shape;

      final inputLayout = _inputLayout(inputShape);
      final inputHeight = inputLayout == ModelInputLayout.nhwc
          ? inputShape[1]
          : inputShape[2];
      final inputWidth = inputLayout == ModelInputLayout.nhwc
          ? inputShape[2]
          : inputShape[3];

      final head = _head(outputShape);
      final shape = _channelsAndAnchors(outputShape, head);
      final effectiveLabels = metadata.labels.isNotEmpty
          ? metadata.labels
          : labels;
      final channels = shape.$1;
      final anchors = shape.$2;
      final hasObjectness =
          head == DetectionHead.yoloRaw &&
          effectiveLabels.isNotEmpty &&
          channels == effectiveLabels.length + 5;

      return ModelConfig(
        modelPath: modelPath,
        displayName: displayName,
        labelsPath: labelsPath,
        labels: effectiveLabels,
        inputWidth: inputWidth,
        inputHeight: inputHeight,
        inputLayout: inputLayout,
        head: head,
        channels: channels,
        anchors: anchors,
        channelMajor: shape.$3,
        hasObjectness: hasObjectness,
        metadataFound: metadata.found,
        task: metadata.task ?? 'detect',
        inputType: input.type.name,
        outputType: output.type.name,
      );
    } finally {
      interpreter.close();
      options.delete();
    }
  }

  static ModelInputLayout _inputLayout(List<int> shape) {
    if (shape.length != 4) {
      throw FormatException(
        'Expected a 4-dimensional image input, got $shape.',
      );
    }
    if (shape[1] == 3) return ModelInputLayout.nchw;
    if (shape[3] == 3) return ModelInputLayout.nhwc;
    return shape[1] == 1 ? ModelInputLayout.nhwc : ModelInputLayout.nchw;
  }

  static DetectionHead _head(List<int> shape) {
    if (shape.length != 3) {
      throw FormatException(
        'Expected a 3-dimensional detection output, got $shape.',
      );
    }
    final first = shape[1];
    final second = shape[2];
    if (first == 6 && second <= 1000) return DetectionHead.yoloEndToEnd;
    if (second == 6 && first <= 1000) return DetectionHead.yoloEndToEnd;
    return DetectionHead.yoloRaw;
  }

  static (int, int, bool) _channelsAndAnchors(
    List<int> shape,
    DetectionHead head,
  ) {
    final first = shape[1];
    final second = shape[2];
    if (head == DetectionHead.yoloEndToEnd) {
      return first == 6 ? (6, second, true) : (6, first, false);
    }
    if (first < second) return (first, second, true);
    return (second, first, false);
  }
}
