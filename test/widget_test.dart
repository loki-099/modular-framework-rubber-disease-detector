import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:litert_test/main.dart';

void main() {
  testWidgets('Home screen shows model, camera, and gallery actions', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.text('Detection model'), findsOneWidget);
    expect(find.textContaining('No model selected'), findsOneWidget);
    expect(find.text('Model library'), findsOneWidget);
    expect(find.text('Live Camera Feed'), findsOneWidget);
    expect(find.text('Upload from Gallery'), findsOneWidget);
    expect(find.text('Detect in Video'), findsOneWidget);
    expect(find.text('No image selected'), findsOneWidget);
  });

  testWidgets('video detection requires an active model', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Detect in Video'));
    await tester.pump();

    expect(
      find.text('Select a model to run detection on a video.'),
      findsOneWidget,
    );
  });

  testWidgets('opens the model library from home', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Model library'));
    await tester.pumpAndSettle();

    expect(find.text('No models in library'), findsOneWidget);
    expect(find.text('Add model'), findsWidgets);
  });
}
