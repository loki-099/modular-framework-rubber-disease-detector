import 'dart:math' as math;

import 'detection_decoder.dart';

class VideoDetectionFrame {
  const VideoDetectionFrame({required this.timestamp, required this.result});

  final Duration timestamp;
  final DetectionResult result;
}

List<Duration> sampleVideoTimestamps(
  Duration duration, {
  double fps = 4,
  int maxFrames = 300,
}) {
  final durationMs = duration.inMilliseconds;
  if (durationMs <= 0 || fps <= 0 || maxFrames <= 0) return const [];

  final fpsInterval = (1000 / fps).ceil();
  final capInterval = (durationMs / maxFrames).ceil();
  final interval = math.max(1, math.max(fpsInterval, capInterval));
  final timestamps = <Duration>[];
  for (
    var ms = 0;
    ms < durationMs && timestamps.length < maxFrames;
    ms += interval
  ) {
    timestamps.add(Duration(milliseconds: ms));
  }
  return List.unmodifiable(timestamps);
}

class VideoDetectionTimeline {
  VideoDetectionTimeline(Iterable<VideoDetectionFrame> frames)
    : frames = List.unmodifiable(
        [...frames]..sort((a, b) => a.timestamp.compareTo(b.timestamp)),
      );

  final List<VideoDetectionFrame> frames;

  VideoDetectionFrame? frameAt(Duration position) {
    if (frames.isEmpty) return null;
    final target = position.inMicroseconds;
    var low = 0;
    var high = frames.length - 1;
    var best = -1;
    while (low <= high) {
      final mid = (low + high) >> 1;
      final timestamp = frames[mid].timestamp.inMicroseconds;
      if (timestamp <= target) {
        best = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return best < 0 ? frames.first : frames[best];
  }

  DetectionResult? resultAt(Duration position) => frameAt(position)?.result;
}
