import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:litert_test/model_library_screen.dart';
import 'package:litert_test/models/model_config.dart';
import 'package:litert_test/services/model_repository.dart';

class _RecordingRepository extends ModelRepository {
  _RecordingRepository() : super(modelRoot: Directory.systemTemp);

  ModelConfig? deleted;

  @override
  Future<void> deleteModel(ModelConfig model) async {
    deleted = model;
  }
}

void main() {
  late Directory root;
  late ModelRepository repository;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    root = await Directory.systemTemp.createTemp('litert_model_screen_');
    repository = ModelRepository(modelRoot: root);
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  testWidgets('shows the empty library state', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: ModelLibraryScreen(
          repository: repository,
          initialModels: const [],
          initialActivePath: null,
        ),
      ),
    );

    expect(find.text('Model library'), findsOneWidget);
    expect(find.text('No models in library'), findsOneWidget);
    expect(find.text('Add model'), findsWidgets);
  });

  testWidgets('renders models and activates the tapped model', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const first = ModelConfig(
      modelPath: 'first',
      displayName: 'first.tflite',
      inputWidth: 320,
      inputHeight: 320,
    );
    const second = ModelConfig(
      modelPath: 'second',
      displayName: 'second.tflite',
      inputWidth: 640,
      inputHeight: 640,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ModelLibraryScreen(
          repository: repository,
          initialModels: const [first, second],
          initialActivePath: first.modelPath,
        ),
      ),
    );

    expect(find.text('first.tflite'), findsOneWidget);
    expect(find.text('second.tflite'), findsOneWidget);
    expect(find.textContaining('320x320 NHWC'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);

    await tester.tap(find.text('second.tflite'));
    await tester.pumpAndSettle();

    expect(await repository.loadActiveModelPath(), second.modelPath);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
  });

  testWidgets('exposes labels and delete actions', (tester) async {
    const model = ModelConfig(modelPath: 'model', displayName: 'model.tflite');

    await tester.pumpWidget(
      MaterialApp(
        home: ModelLibraryScreen(
          repository: repository,
          initialModels: const [model],
          initialActivePath: model.modelPath,
        ),
      ),
    );

    await tester.tap(find.byTooltip('Model actions'));
    await tester.pumpAndSettle();

    expect(find.text('Pair labels.txt'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
  });

  testWidgets('deletes a model after confirmation', (tester) async {
    final recordingRepository = _RecordingRepository();
    const model = ModelConfig(
      modelPath: 'delete_me',
      displayName: 'delete_me.tflite',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ModelLibraryScreen(
          repository: recordingRepository,
          initialModels: const [model],
          initialActivePath: model.modelPath,
        ),
      ),
    );

    await tester.tap(find.byTooltip('Model actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Delete model?'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(recordingRepository.deleted?.modelPath, model.modelPath);
    expect(find.text('No models in library'), findsOneWidget);
  });
}
