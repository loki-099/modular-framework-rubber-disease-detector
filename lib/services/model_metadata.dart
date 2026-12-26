import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

class ModelMetadata {
  const ModelMetadata({
    this.labels = const [],
    this.inputWidth,
    this.inputHeight,
    this.endToEnd,
    this.nms,
    this.task,
    this.found = false,
  });

  final List<String> labels;
  final int? inputWidth;
  final int? inputHeight;
  final bool? endToEnd;
  final bool? nms;
  final String? task;
  final bool found;

  static ModelMetadata fromBytes(Uint8List bytes) {
    final Map<String, dynamic>? json =
        _fromZip(bytes) ?? _fromAppendedJson(bytes);
    if (json == null) return const ModelMetadata();
    return ModelMetadata(
      labels: _parseNames(json['names']),
      inputWidth: _parseImageSize(json['imgsz']).$1,
      inputHeight: _parseImageSize(json['imgsz']).$2,
      endToEnd: _parseBool(json['end2end']) ?? _parseArgsBool(json, 'end2end'),
      nms: _parseBool(json['nms']) ?? _parseArgsBool(json, 'nms'),
      task: json['task']?.toString(),
      found: true,
    );
  }

  static Map<String, dynamic>? _fromZip(Uint8List bytes) {
    if (bytes.length < 4 || bytes[0] != 0x50 || bytes[1] != 0x4B) {
      return null;
    }
    try {
      final archive = ZipDecoder().decodeBytes(bytes, verify: false);
      for (final file in archive.files) {
        if (!file.isFile) continue;
        final name = file.name.toLowerCase();
        if (!name.endsWith('metadata.json')) continue;
        final decoded = jsonDecode(utf8.decode(file.content));
        if (decoded is Map<String, dynamic>) return decoded;
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  static Map<String, dynamic>? _fromAppendedJson(Uint8List bytes) {
    try {
      final text = utf8.decode(bytes, allowMalformed: true);
      const markers = ['"task"', '"names"', '"imgsz"'];
      for (final marker in markers) {
        var searchFrom = 0;
        var attempts = 0;
        while (attempts < 8) {
          final markerIndex = text.indexOf(marker, searchFrom);
          if (markerIndex < 0) break;
          attempts++;
          searchFrom = markerIndex + marker.length;
          final start = text.lastIndexOf('{', markerIndex);
          if (start < 0 || markerIndex - start > 200000) continue;
          final candidate = _balancedObject(text, start);
          if (candidate == null) continue;
          try {
            final decoded = jsonDecode(candidate);
            if (decoded is Map<String, dynamic> &&
                (decoded.containsKey('names') ||
                    decoded.containsKey('task') ||
                    decoded.containsKey('imgsz'))) {
              return decoded;
            }
          } catch (_) {
            continue;
          }
        }
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  static String? _balancedObject(String text, int start) {
    var depth = 0;
    var inString = false;
    var escaped = false;
    for (var i = start; i < text.length; i++) {
      final code = text.codeUnitAt(i);
      if (inString) {
        if (escaped) {
          escaped = false;
        } else if (code == 0x5C) {
          escaped = true;
        } else if (code == 0x22) {
          inString = false;
        }
        continue;
      }
      if (code == 0x22) {
        inString = true;
      } else if (code == 0x7B) {
        depth++;
      } else if (code == 0x7D) {
        depth--;
        if (depth == 0) return text.substring(start, i + 1);
      }
    }
    return null;
  }

  static List<String> _parseNames(Object? value) {
    if (value is List) {
      return value.map((name) => name.toString()).toList(growable: false);
    }
    if (value is Map) {
      final entries =
          value.entries
              .map((entry) {
                final key = int.tryParse(entry.key.toString());
                return (key: key, value: entry.value.toString());
              })
              .where((entry) => entry.key != null)
              .toList()
            ..sort((a, b) => a.key!.compareTo(b.key!));
      return entries.map((entry) => entry.value).toList(growable: false);
    }
    return const [];
  }

  static (int?, int?) _parseImageSize(Object? value) {
    if (value is num) {
      final size = value.toInt();
      return (size, size);
    }
    if (value is List && value.isNotEmpty) {
      final first = (value.first as num?)?.toInt();
      final second = value.length > 1 ? (value[1] as num?)?.toInt() : first;
      return (first, second);
    }
    return (null, null);
  }

  static bool? _parseBool(Object? value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      if (value.toLowerCase() == 'true') return true;
      if (value.toLowerCase() == 'false') return false;
    }
    return null;
  }

  static bool? _parseArgsBool(Map<String, dynamic> json, String key) {
    final args = json['args'];
    if (args is Map) return _parseBool(args[key]);
    return null;
  }
}
