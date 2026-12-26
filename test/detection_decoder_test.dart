import 'dart:typed_data';

import 'package:flutter_litert/flutter_litert.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:litert_test/models/model_config.dart';
import 'package:litert_test/services/detection_decoder.dart';

ModelConfig _config({
  required DetectionHead head,
  required int channels,
  required int anchors,
  required bool channelMajor,
  List<String> labels = const ['cat', 'dog'],
}) {
  return ModelConfig(
    modelPath: 'model.tflite',
    displayName: 'model.tflite',
    inputWidth: 640,
    inputHeight: 640,
    head: head,
    channels: channels,
    anchors: anchors,
    channelMajor: channelMajor,
    labels: labels,
  );
}

LetterboxParams _identityLetterbox() {
  return computeLetterboxParams(
    srcWidth: 640,
    srcHeight: 640,
    targetWidth: 640,
    targetHeight: 640,
  );
}

void main() {
  const settings = DetectorSettings(
    confidence: 0.25,
    iou: 0.45,
    maxDetections: 10,
  );

  test('decodes a raw YOLO26 channel-major detection', () {
    final detections = DetectionDecoder.decode(
      output: Float32List.fromList([320, 320, 100, 100, 0.9, 0.1]),
      config: _config(
        head: DetectionHead.yoloRaw,
        channels: 6,
        anchors: 1,
        channelMajor: true,
      ),
      settings: settings,
      letterbox: _identityLetterbox(),
      sourceWidth: 640,
      sourceHeight: 640,
    );

    expect(detections, hasLength(1));
    expect(detections.single.cls, 0);
    expect(detections.single.score, closeTo(0.9, 1e-6));
    expect(detections.single.bboxXYXY, orderedEquals([270, 270, 370, 370]));
  });

  test('decodes a raw YOLO26 anchor-major detection', () {
    final detections = DetectionDecoder.decode(
      output: Float32List.fromList([320, 320, 100, 100, 0.1, 0.8]),
      config: _config(
        head: DetectionHead.yoloRaw,
        channels: 6,
        anchors: 1,
        channelMajor: false,
      ),
      settings: settings,
      letterbox: _identityLetterbox(),
      sourceWidth: 640,
      sourceHeight: 640,
    );

    expect(detections, hasLength(1));
    expect(detections.single.cls, 1);
  });

  test('decodes normalized raw coordinates', () {
    final detections = DetectionDecoder.decode(
      output: Float32List.fromList([0.5, 0.5, 0.1, 0.1, 0.9, 0.1]),
      config: _config(
        head: DetectionHead.yoloRaw,
        channels: 6,
        anchors: 1,
        channelMajor: true,
      ),
      settings: settings,
      letterbox: _identityLetterbox(),
      sourceWidth: 640,
      sourceHeight: 640,
    );

    expect(detections, hasLength(1));
    final box = detections.single.bboxXYXY;
    expect(box[0], closeTo(288, 1e-4));
    expect(box[1], closeTo(288, 1e-4));
    expect(box[2], closeTo(352, 1e-4));
    expect(box[3], closeTo(352, 1e-4));
  });

  test('applies sigmoid to raw logits', () {
    final detections = DetectionDecoder.decode(
      output: Float32List.fromList([320, 320, 100, 100, 2.0]),
      config: _config(
        head: DetectionHead.yoloRaw,
        channels: 5,
        anchors: 1,
        channelMajor: true,
        labels: const ['cat'],
      ),
      settings: const DetectorSettings(confidence: 0.5),
      letterbox: _identityLetterbox(),
      sourceWidth: 640,
      sourceHeight: 640,
    );

    expect(detections, hasLength(1));
    expect(detections.single.score, closeTo(0.880797, 1e-5));
  });

  test('maps letterboxed coordinates back to the source image', () {
    final letterbox = computeLetterboxParams(
      srcWidth: 1280,
      srcHeight: 720,
      targetWidth: 640,
      targetHeight: 640,
    );
    final detections = DetectionDecoder.decode(
      output: Float32List.fromList([320, 320, 100, 100, 0.9, 0.1]),
      config: _config(
        head: DetectionHead.yoloRaw,
        channels: 6,
        anchors: 1,
        channelMajor: true,
      ),
      settings: settings,
      letterbox: letterbox,
      sourceWidth: 1280,
      sourceHeight: 720,
    );

    expect(detections, hasLength(1));
    expect(detections.single.bboxXYXY, orderedEquals([540, 260, 740, 460]));
  });

  test('decodes end-to-end rows and applies class-aware NMS', () {
    final detections = DetectionDecoder.decode(
      output: Float32List.fromList([
        0,
        0,
        100,
        100,
        0.9,
        0,
        10,
        10,
        90,
        90,
        0.8,
        0,
        200,
        200,
        300,
        300,
        0.7,
        1,
      ]),
      config: _config(
        head: DetectionHead.yoloEndToEnd,
        channels: 6,
        anchors: 3,
        channelMajor: false,
      ),
      settings: settings,
      letterbox: _identityLetterbox(),
      sourceWidth: 640,
      sourceHeight: 640,
    );

    expect(detections, hasLength(2));
    expect(detections.first.cls, 0);
    expect(detections.last.cls, 1);
  });

  test('filters detections below the confidence threshold', () {
    final detections = DetectionDecoder.decode(
      output: Float32List.fromList([320, 320, 100, 100, 0.1, 0.05]),
      config: _config(
        head: DetectionHead.yoloRaw,
        channels: 6,
        anchors: 1,
        channelMajor: true,
      ),
      settings: settings,
      letterbox: _identityLetterbox(),
      sourceWidth: 640,
      sourceHeight: 640,
    );

    expect(detections, isEmpty);
  });
}
