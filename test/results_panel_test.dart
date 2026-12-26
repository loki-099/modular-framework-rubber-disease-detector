import 'package:flutter/material.dart';
import 'package:flutter_litert/flutter_litert.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:litert_test/models/model_config.dart';
import 'package:litert_test/services/detection_decoder.dart';
import 'package:litert_test/theme/app_theme.dart';
import 'package:litert_test/widgets/results_panel.dart';

void main() {
  testWidgets('ResultsPanel aggregates total and per-class rubber leaf counts', (
    tester,
  ) async {
    const model = ModelConfig(
      modelPath: 'rubber_yolo.tflite',
      displayName: 'yolov8n_rubber.tflite',
      labels: [
        'Powdery mildew',
        'Colletotrichum leaf disease',
        'Pestalotiopsis leaf spot',
        'Healthy rubber leaves',
      ],
    );
    final result = DetectionResult(
      detections: [
        Detection(cls: 0, score: 0.91, bboxXYXY: const [10, 10, 80, 80]),
        Detection(cls: 0, score: 0.85, bboxXYXY: const [100, 20, 160, 90]),
        Detection(cls: 3, score: 0.95, bboxXYXY: const [200, 50, 280, 150]),
      ],
      sourceWidth: 640,
      sourceHeight: 480,
      inferenceMicros: 24500,
      preprocessMicros: 5200,
      decodeMicros: 1300,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ResultsPanel(
            model: model,
            acceleratorLabel: 'XNNPACK',
            result: result,
            fps: 18.4,
          ),
        ),
      ),
    );

    expect(find.text('Detection results'), findsOneWidget);
    expect(find.text('XNNPACK'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('24.5 ms'), findsOneWidget);
    expect(find.text('18.4'), findsOneWidget);
    expect(find.text('Powdery mildew'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Healthy rubber leaves'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
  });
}
