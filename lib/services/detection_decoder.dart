import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_litert/flutter_litert.dart';

import '../models/model_config.dart';

class DetectionResult {
  const DetectionResult({
    required this.detections,
    required this.sourceWidth,
    required this.sourceHeight,
    required this.inferenceMicros,
    required this.preprocessMicros,
    required this.decodeMicros,
  });

  final List<Detection> detections;
  final int sourceWidth;
  final int sourceHeight;
  final int inferenceMicros;
  final int preprocessMicros;
  final int decodeMicros;
}

class DetectionDecoder {
  const DetectionDecoder._();

  static List<Detection> decode({
    required Float32List output,
    required ModelConfig config,
    required DetectorSettings settings,
    required LetterboxParams letterbox,
    required int sourceWidth,
    required int sourceHeight,
  }) {
    final candidates = config.head == DetectionHead.yoloEndToEnd
        ? _decodeEndToEnd(
            output: output,
            config: config,
            settings: settings,
            letterbox: letterbox,
            sourceWidth: sourceWidth,
            sourceHeight: sourceHeight,
          )
        : _decodeRaw(
            output: output,
            config: config,
            settings: settings,
            letterbox: letterbox,
            sourceWidth: sourceWidth,
            sourceHeight: sourceHeight,
          );
    return _nms(candidates, settings.iou, settings.maxDetections);
  }

  static List<Detection> _decodeRaw({
    required Float32List output,
    required ModelConfig config,
    required DetectorSettings settings,
    required LetterboxParams letterbox,
    required int sourceWidth,
    required int sourceHeight,
  }) {
    final channels = config.channels;
    final anchors = config.anchors;
    final expected = channels * anchors;
    if (output.length < expected) {
      throw FormatException(
        'Output has ${output.length} values, expected $expected.',
      );
    }

    final classOffset = config.hasObjectness ? 5 : 4;
    final classCount = math.max(1, channels - classOffset);
    final sigmoidScores = _useSigmoid(
      output: output,
      channels: channels,
      anchors: anchors,
      channelMajor: config.channelMajor,
      startChannel: classOffset,
      activation: settings.scoreActivation,
    );
    final normalized = _coordinatesNormalized(
      output: output,
      channels: channels,
      anchors: anchors,
      channelMajor: config.channelMajor,
    );
    final inputWidth = config.inputWidth.toDouble();
    final inputHeight = config.inputHeight.toDouble();
    final candidates = <Detection>[];

    for (var anchor = 0; anchor < anchors; anchor++) {
      final x =
          _read(output, channels, anchors, config.channelMajor, anchor, 0) *
          (normalized ? inputWidth : 1);
      final y =
          _read(output, channels, anchors, config.channelMajor, anchor, 1) *
          (normalized ? inputHeight : 1);
      final w =
          _read(output, channels, anchors, config.channelMajor, anchor, 2) *
          (normalized ? inputWidth : 1);
      final h =
          _read(output, channels, anchors, config.channelMajor, anchor, 3) *
          (normalized ? inputHeight : 1);

      var bestScore = -1.0;
      var bestClass = 0;
      for (var c = 0; c < classCount; c++) {
        final raw = _read(
          output,
          channels,
          anchors,
          config.channelMajor,
          anchor,
          classOffset + c,
        );
        final score = sigmoidScores ? _sigmoid(raw) : raw;
        if (score > bestScore) {
          bestScore = score;
          bestClass = c;
        }
      }
      if (config.hasObjectness) {
        final rawObjectness = _read(
          output,
          channels,
          anchors,
          config.channelMajor,
          anchor,
          4,
        );
        final objectness = sigmoidScores
            ? _sigmoid(rawObjectness)
            : rawObjectness;
        bestScore *= objectness;
      }
      if (bestScore < settings.confidence) continue;

      final box = _toSourceBox(
        x - w / 2,
        y - h / 2,
        x + w / 2,
        y + h / 2,
        letterbox,
        sourceWidth,
        sourceHeight,
      );
      if (box == null) continue;
      candidates.add(
        Detection(cls: bestClass, score: bestScore, bboxXYXY: box),
      );
    }
    return candidates;
  }

  static List<Detection> _decodeEndToEnd({
    required Float32List output,
    required ModelConfig config,
    required DetectorSettings settings,
    required LetterboxParams letterbox,
    required int sourceWidth,
    required int sourceHeight,
  }) {
    final channels = config.channels;
    final anchors = config.anchors;
    final expected = channels * anchors;
    if (output.length < expected) {
      throw FormatException(
        'Output has ${output.length} values, expected $expected.',
      );
    }

    final sigmoidScores = _useSigmoid(
      output: output,
      channels: channels,
      anchors: anchors,
      channelMajor: config.channelMajor,
      startChannel: 4,
      activation: settings.scoreActivation,
      endToEnd: true,
    );
    final normalized = _coordinatesNormalized(
      output: output,
      channels: channels,
      anchors: anchors,
      channelMajor: config.channelMajor,
      endToEnd: true,
    );
    final inputWidth = config.inputWidth.toDouble();
    final inputHeight = config.inputHeight.toDouble();
    final candidates = <Detection>[];

    for (var anchor = 0; anchor < anchors; anchor++) {
      final x1 =
          _read(output, channels, anchors, config.channelMajor, anchor, 0) *
          (normalized ? inputWidth : 1);
      final y1 =
          _read(output, channels, anchors, config.channelMajor, anchor, 1) *
          (normalized ? inputHeight : 1);
      final x2 =
          _read(output, channels, anchors, config.channelMajor, anchor, 2) *
          (normalized ? inputWidth : 1);
      final y2 =
          _read(output, channels, anchors, config.channelMajor, anchor, 3) *
          (normalized ? inputHeight : 1);
      final rawScore = _read(
        output,
        channels,
        anchors,
        config.channelMajor,
        anchor,
        4,
      );
      final score = sigmoidScores ? _sigmoid(rawScore) : rawScore;
      if (score < settings.confidence) continue;

      final rawClass = _read(
        output,
        channels,
        anchors,
        config.channelMajor,
        anchor,
        5,
      );
      final classId = rawClass.round().clamp(0, 1 << 30).toInt();
      final box = _toSourceBox(
        x1,
        y1,
        x2,
        y2,
        letterbox,
        sourceWidth,
        sourceHeight,
      );
      if (box == null) continue;
      candidates.add(Detection(cls: classId, score: score, bboxXYXY: box));
    }
    return candidates;
  }

  static List<double>? _toSourceBox(
    double x1,
    double y1,
    double x2,
    double y2,
    LetterboxParams letterbox,
    int sourceWidth,
    int sourceHeight,
  ) {
    final left = ((x1 - letterbox.padLeft) / letterbox.scale).clamp(
      0.0,
      sourceWidth.toDouble(),
    );
    final top = ((y1 - letterbox.padTop) / letterbox.scale).clamp(
      0.0,
      sourceHeight.toDouble(),
    );
    final right = ((x2 - letterbox.padLeft) / letterbox.scale).clamp(
      0.0,
      sourceWidth.toDouble(),
    );
    final bottom = ((y2 - letterbox.padTop) / letterbox.scale).clamp(
      0.0,
      sourceHeight.toDouble(),
    );
    if (right <= left || bottom <= top) return null;
    return [left, top, right, bottom];
  }

  static List<Detection> _nms(
    List<Detection> candidates,
    double iouThreshold,
    int maxDetections,
  ) {
    if (candidates.isEmpty) return const [];
    candidates.sort((a, b) => b.score.compareTo(a.score));
    if (candidates.length > 3000) {
      candidates = candidates.sublist(0, 3000);
    }

    final kept = <Detection>[];
    for (final candidate in candidates) {
      var suppressed = false;
      for (final existing in kept) {
        if (candidate.cls != existing.cls) continue;
        if (_iou(candidate.bboxXYXY, existing.bboxXYXY) > iouThreshold) {
          suppressed = true;
          break;
        }
      }
      if (suppressed) continue;
      kept.add(candidate);
      if (kept.length >= maxDetections) break;
    }
    return kept;
  }

  static double _iou(List<double> a, List<double> b) {
    final xx1 = math.max(a[0], b[0]);
    final yy1 = math.max(a[1], b[1]);
    final xx2 = math.min(a[2], b[2]);
    final yy2 = math.min(a[3], b[3]);
    final inter = math.max(0.0, xx2 - xx1) * math.max(0.0, yy2 - yy1);
    if (inter <= 0) return 0;
    final areaA = math.max(0.0, a[2] - a[0]) * math.max(0.0, a[3] - a[1]);
    final areaB = math.max(0.0, b[2] - b[0]) * math.max(0.0, b[3] - b[1]);
    return inter / (areaA + areaB - inter + 1e-7);
  }

  static double _read(
    Float32List output,
    int channels,
    int anchors,
    bool channelMajor,
    int anchor,
    int channel,
  ) {
    return channelMajor
        ? output[channel * anchors + anchor]
        : output[anchor * channels + channel];
  }

  static bool _useSigmoid({
    required Float32List output,
    required int channels,
    required int anchors,
    required bool channelMajor,
    required int startChannel,
    required ScoreActivation activation,
    bool endToEnd = false,
  }) {
    if (activation == ScoreActivation.logits) return true;
    if (activation == ScoreActivation.probabilities) return false;

    var maxScore = -1e9;
    final classChannels = endToEnd ? 1 : channels - startChannel;
    for (var anchor = 0; anchor < anchors; anchor++) {
      for (var c = 0; c < classChannels; c++) {
        final value = _read(
          output,
          channels,
          anchors,
          channelMajor,
          anchor,
          startChannel + c,
        );
        if (value > maxScore) maxScore = value;
      }
    }
    return maxScore > 1.0001;
  }

  static bool _coordinatesNormalized({
    required Float32List output,
    required int channels,
    required int anchors,
    required bool channelMajor,
    bool endToEnd = false,
  }) {
    var maxCoordinate = 0.0;
    final checkAnchors = math.min(anchors, 100);
    for (var anchor = 0; anchor < checkAnchors; anchor++) {
      final limit = endToEnd ? 4 : 4;
      for (var c = 0; c < limit; c++) {
        final value = _read(
          output,
          channels,
          anchors,
          channelMajor,
          anchor,
          c,
        ).abs();
        if (value > maxCoordinate) maxCoordinate = value;
      }
    }
    return maxCoordinate <= 2.0;
  }

  static double _sigmoid(double value) {
    if (value >= 0) {
      final z = math.exp(-value);
      return 1 / (1 + z);
    }
    final z = math.exp(value);
    return z / (1 + z);
  }
}
