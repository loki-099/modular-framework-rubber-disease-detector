import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:litert_test/services/model_metadata.dart';

void main() {
  test('reads metadata appended to a tflite file', () {
    final json = jsonEncode({
      'task': 'detect',
      'names': ['cat', 'dog'],
      'imgsz': [320, 320],
      'end2end': true,
    });
    final bytes = Uint8List.fromList([
      0x18,
      0x00,
      0x00,
      0x00,
      ...utf8.encode(json),
    ]);

    final metadata = ModelMetadata.fromBytes(bytes);

    expect(metadata.found, isTrue);
    expect(metadata.labels, orderedEquals(['cat', 'dog']));
    expect(metadata.inputWidth, 320);
    expect(metadata.inputHeight, 320);
    expect(metadata.endToEnd, isTrue);
    expect(metadata.task, 'detect');
  });

  test('reads metadata from a zip archive', () {
    final json = jsonEncode({
      'task': 'detect',
      'names': {'1': 'dog', '0': 'cat'},
      'imgsz': 640,
      'args': {'nms': false},
    });
    final archive = Archive()
      ..addFile(ArchiveFile.string('metadata.json', json));
    final bytes = ZipEncoder().encodeBytes(archive);

    final metadata = ModelMetadata.fromBytes(bytes);

    expect(metadata.found, isTrue);
    expect(metadata.labels, orderedEquals(['cat', 'dog']));
    expect(metadata.inputWidth, 640);
    expect(metadata.inputHeight, 640);
    expect(metadata.nms, isFalse);
  });

  test('returns empty metadata for unknown bytes', () {
    final metadata = ModelMetadata.fromBytes(Uint8List.fromList([1, 2, 3, 4]));

    expect(metadata.found, isFalse);
    expect(metadata.labels, isEmpty);
  });
}
