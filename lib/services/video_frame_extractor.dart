import 'dart:math' as math;
import 'dart:typed_data';

import 'package:snapframes/snapframes.dart' as snapframes;

abstract class VideoFrameExtractor {
  Future<Duration> duration(String source);

  Future<Uint8List?> frameAt(
    String source,
    Duration position, {
    int maxWidth = 640,
    int maxHeight = 640,
  });

  Future<List<Uint8List?>> framesAt(
    String source,
    List<Duration> positions, {
    int maxWidth = 640,
    int maxHeight = 640,
  }) async {
    final result = List<Uint8List?>.filled(positions.length, null);
    for (var index = 0; index < positions.length; index++) {
      result[index] = await frameAt(
        source,
        positions[index],
        maxWidth: maxWidth,
        maxHeight: maxHeight,
      );
    }
    return result;
  }
}

class SnapframesVideoFrameExtractor implements VideoFrameExtractor {
  const SnapframesVideoFrameExtractor();

  static const int _batchSize = 8;

  @override
  Future<Duration> duration(String source) {
    return snapframes.getDuration(source);
  }

  @override
  Future<Uint8List?> frameAt(
    String source,
    Duration position, {
    int maxWidth = 640,
    int maxHeight = 640,
  }) async {
    try {
      return await snapframes.getFrameBytes(
        snapframes.SnapRequest(
          source: source,
          timestampMs: position.inMilliseconds,
          width: maxWidth,
          height: maxHeight,
          format: snapframes.SnapImageFormat.jpg,
          quality: 88,
        ),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<Uint8List?>> framesAt(
    String source,
    List<Duration> positions, {
    int maxWidth = 640,
    int maxHeight = 640,
  }) async {
    final result = List<Uint8List?>.filled(positions.length, null);
    for (var start = 0; start < positions.length; start += _batchSize) {
      final end = math.min(start + _batchSize, positions.length);
      final batch = positions.sublist(start, end);
      final timestamps = [
        for (final position in batch) position.inMilliseconds,
      ];
      try {
        final frames = await snapframes.getFramesBytes(
          snapframes.BatchRequest(
            source: source,
            timestampsMs: timestamps,
            width: maxWidth,
            height: maxHeight,
            format: snapframes.SnapImageFormat.jpg,
            quality: 88,
          ),
        );
        if (frames.length == batch.length) {
          for (var index = 0; index < batch.length; index++) {
            result[start + index] = frames[index];
          }
          continue;
        }
      } catch (_) {}
      for (var index = 0; index < batch.length; index++) {
        result[start + index] = await frameAt(
          source,
          batch[index],
          maxWidth: maxWidth,
          maxHeight: maxHeight,
        );
      }
    }
    return result;
  }
}
