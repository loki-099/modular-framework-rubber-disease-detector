import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:litert_test/models/model_config.dart';
import 'package:litert_test/theme/app_theme.dart';
import 'package:litert_test/widgets/settings_dialog.dart';

void main() {
  testWidgets('settings dialog exposes core controls, collapsible advanced, and saves accelerator', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    DetectorSettings? saved;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                saved = await showDialog<DetectorSettings>(
                  context: context,
                  builder: (_) => const DetectorSettingsDialog(
                    settings: DetectorSettings(),
                  ),
                );
              },
              child: const Text('Open settings'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();

    expect(find.text('Inference accelerator'), findsOneWidget);
    expect(find.text('XNNPACK (CPU optimized)'), findsOneWidget);
    expect(find.text('Advanced'), findsOneWidget);

    await tester.tap(find.byType(DropdownButtonFormField<DetectorAccelerator>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('GPU (OpenGL/OpenCL)').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(saved?.accelerator, DetectorAccelerator.gpu);
  });
}
