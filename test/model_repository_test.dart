import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:litert_test/models/model_config.dart';
import 'package:litert_test/services/model_repository.dart';

void main() {
  late Directory root;
  late ModelRepository repository;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    root = await Directory.systemTemp.createTemp('litert_model_library_');
    repository = ModelRepository(modelRoot: root);
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  Future<File> writeModel(String name) async {
    final directory = Directory(p.join(root.path, name));
    await directory.create(recursive: true);
    final file = File(p.join(directory.path, 'model.tflite'));
    await file.writeAsBytes([1, 2, 3]);
    return file;
  }

  test('persists the library and active model', () async {
    final file = await writeModel('first');
    final model = ModelConfig(
      modelPath: file.path,
      displayName: 'first.tflite',
    );

    await repository.upsertModel(model);
    await repository.setActiveModel(model);

    final library = await repository.loadLibrary();
    expect(library.map((entry) => entry.displayName), ['first.tflite']);
    expect(await repository.loadActiveModelPath(), file.path);
  });

  test('pairs labels and updates objectness', () async {
    final file = await writeModel('labels_model');
    final model = ModelConfig(
      modelPath: file.path,
      displayName: 'labels_model.tflite',
      channels: 85,
      head: DetectionHead.yoloRaw,
    );
    await repository.upsertModel(model);

    final labelsFile = File(p.join(root.path, 'source_labels.txt'));
    await labelsFile.writeAsString(
      List.generate(80, (index) => 'class_$index').join('\n'),
    );

    final updated = await repository.attachLabelsFile(model, labelsFile.path);

    expect(updated.labels, hasLength(80));
    expect(updated.hasObjectness, isTrue);
    expect(updated.labelsPath, isNotNull);
    expect(await File(updated.labelsPath!).exists(), isTrue);

    final library = await repository.loadLibrary();
    expect(library.single.labels, hasLength(80));
    expect(library.single.hasObjectness, isTrue);
  });

  test('deletes a model, its files, and active selection', () async {
    final file = await writeModel('delete_me');
    final labelsFile = File(p.join(p.dirname(file.path), 'labels.txt'));
    await labelsFile.writeAsString('a\nb\n');
    final model = ModelConfig(
      modelPath: file.path,
      displayName: 'delete_me.tflite',
      labelsPath: labelsFile.path,
      labels: const ['a', 'b'],
    );
    await repository.upsertModel(model);
    await repository.setActiveModel(model);

    await repository.deleteModel(model);

    expect(await repository.loadLibrary(), isEmpty);
    expect(await repository.loadActiveModelPath(), isNull);
    expect(await Directory(p.dirname(file.path)).exists(), isFalse);
  });

  test('migrates the legacy single-model entry', () async {
    final file = await writeModel('legacy');
    final model = ModelConfig(
      modelPath: file.path,
      displayName: 'legacy.tflite',
    );
    SharedPreferences.setMockInitialValues({'detector.model': model.encode()});

    final library = await repository.loadLibrary();

    expect(library.single.displayName, 'legacy.tflite');
    expect(await repository.loadActiveModelPath(), file.path);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('detector.model'), isNull);
  });
}
