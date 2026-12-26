import 'package:flutter_test/flutter_test.dart';

import 'package:litert_test/models/model_config.dart';

void main() {
  group('DetectorSettings', () {
    test('defaults to XNNPACK', () {
      const settings = DetectorSettings();
      expect(settings.accelerator, DetectorAccelerator.xnnpack);
    });

    test('round-trips the selected accelerator', () {
      const settings = DetectorSettings(accelerator: DetectorAccelerator.gpu);
      final decoded = DetectorSettings.decode(settings.encode());
      expect(decoded.accelerator, DetectorAccelerator.gpu);
    });

    test('falls back to XNNPACK for missing or unknown values', () {
      expect(
        DetectorSettings.fromJson({'accelerator': 'npu'}).accelerator,
        DetectorAccelerator.xnnpack,
      );
      expect(
        DetectorSettings.fromJson({}).accelerator,
        DetectorAccelerator.xnnpack,
      );
    });
  });
}
