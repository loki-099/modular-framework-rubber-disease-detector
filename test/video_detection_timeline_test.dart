import 'package:flutter_test/flutter_test.dart';

import 'package:litert_test/services/detection_decoder.dart';
import 'package:litert_test/services/video_detection_timeline.dart';

DetectionResult _result(int width) {
  return DetectionResult(
    detections: const [],
    sourceWidth: width,
    sourceHeight: width,
    inferenceMicros: 1,
    preprocessMicros: 1,
    decodeMicros: 1,
  );
}

void main() {
  group('sampleVideoTimestamps', () {
    test('samples at four frames per second', () {
      final timestamps = sampleVideoTimestamps(const Duration(seconds: 10));

      expect(timestamps, hasLength(40));
      expect(timestamps.first, Duration.zero);
      expect(timestamps[1], const Duration(milliseconds: 250));
      expect(timestamps.last, const Duration(milliseconds: 9750));
    });

    test('caps long videos at three hundred frames', () {
      final timestamps = sampleVideoTimestamps(const Duration(minutes: 10));

      expect(timestamps, hasLength(300));
      expect(timestamps.first, Duration.zero);
      expect(timestamps[1], const Duration(seconds: 2));
      expect(timestamps.last, lessThan(const Duration(minutes: 10)));
    });

    test('returns no timestamps for invalid input', () {
      expect(sampleVideoTimestamps(Duration.zero), isEmpty);
      expect(sampleVideoTimestamps(const Duration(milliseconds: -1)), isEmpty);
      expect(
        sampleVideoTimestamps(const Duration(seconds: 1), fps: 0),
        isEmpty,
      );
      expect(
        sampleVideoTimestamps(const Duration(seconds: 1), maxFrames: 0),
        isEmpty,
      );
    });
  });

  group('VideoDetectionTimeline', () {
    test('sorts frames and selects the latest frame at a position', () {
      final early = VideoDetectionFrame(
        timestamp: const Duration(seconds: 1),
        result: _result(100),
      );
      final late = VideoDetectionFrame(
        timestamp: const Duration(seconds: 3),
        result: _result(300),
      );
      final timeline = VideoDetectionTimeline([late, early]);

      expect(timeline.frames.first.timestamp, const Duration(seconds: 1));
      expect(timeline.resultAt(Duration.zero), same(early.result));
      expect(timeline.resultAt(const Duration(seconds: 1)), same(early.result));
      expect(timeline.resultAt(const Duration(seconds: 2)), same(early.result));
      expect(timeline.resultAt(const Duration(seconds: 3)), same(late.result));
      expect(timeline.resultAt(const Duration(seconds: 9)), same(late.result));
    });

    test('returns null when the timeline is empty', () {
      final timeline = VideoDetectionTimeline(const []);

      expect(timeline.frameAt(Duration.zero), isNull);
      expect(timeline.resultAt(const Duration(seconds: 1)), isNull);
    });
  });
}
