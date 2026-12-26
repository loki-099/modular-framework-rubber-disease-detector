import 'package:flutter/material.dart';

import '../models/model_config.dart';

class DetectorSettingsDialog extends StatefulWidget {
  const DetectorSettingsDialog({super.key, required this.settings});

  final DetectorSettings settings;

  @override
  State<DetectorSettingsDialog> createState() => _DetectorSettingsDialogState();
}

class _DetectorSettingsDialogState extends State<DetectorSettingsDialog> {
  late DetectorSettings _settings = widget.settings;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Detection settings'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _slider(
                label: 'Confidence threshold',
                value: _settings.confidence,
                min: 0.05,
                max: 0.95,
                divisions: 18,
                display: _settings.confidence.toStringAsFixed(2),
                onChanged: (value) => setState(
                  () => _settings = _settings.copyWith(confidence: value),
                ),
              ),
              _slider(
                label: 'NMS IoU threshold',
                value: _settings.iou,
                min: 0.1,
                max: 0.9,
                divisions: 16,
                display: _settings.iou.toStringAsFixed(2),
                onChanged: (value) =>
                    setState(() => _settings = _settings.copyWith(iou: value)),
              ),
              _slider(
                label: 'Max detections',
                value: _settings.maxDetections.toDouble(),
                min: 1,
                max: 50,
                divisions: 49,
                display: '${_settings.maxDetections}',
                onChanged: (value) => setState(
                  () => _settings = _settings.copyWith(
                    maxDetections: value.round(),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<DetectorAccelerator>(
                isExpanded: true,
                initialValue: _settings.accelerator,
                decoration: const InputDecoration(
                  labelText: 'Inference accelerator',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: DetectorAccelerator.xnnpack,
                    child: Text('XNNPACK (CPU optimized)'),
                  ),
                  DropdownMenuItem(
                    value: DetectorAccelerator.gpu,
                    child: Text('GPU (OpenGL/OpenCL)'),
                  ),
                  DropdownMenuItem(
                    value: DetectorAccelerator.cpu,
                    child: Text('CPU (no delegate)'),
                  ),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(
                    () => _settings = _settings.copyWith(accelerator: value),
                  );
                },
              ),
              const SizedBox(height: 6),
              Text(
                'GPU may fall back to CPU for unsupported models.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<NormalizationPreset>(
                isExpanded: true,
                initialValue: _settings.normalization,
                decoration: const InputDecoration(
                  labelText: 'Input normalization',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: NormalizationPreset.zeroToOne,
                    child: Text('0 to 1'),
                  ),
                  DropdownMenuItem(
                    value: NormalizationPreset.minusOneToOne,
                    child: Text('-1 to 1'),
                  ),
                  DropdownMenuItem(
                    value: NormalizationPreset.imagenet,
                    child: Text('ImageNet mean/std'),
                  ),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(
                    () => _settings = _settings.copyWith(normalization: value),
                  );
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<OutputOverride>(
                isExpanded: true,
                initialValue: _settings.outputOverride,
                decoration: const InputDecoration(
                  labelText: 'Output format',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: OutputOverride.auto,
                    child: Text('Auto-detect'),
                  ),
                  DropdownMenuItem(
                    value: OutputOverride.raw,
                    child: Text('YOLO raw head'),
                  ),
                  DropdownMenuItem(
                    value: OutputOverride.endToEnd,
                    child: Text('YOLO end-to-end head'),
                  ),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(
                    () => _settings = _settings.copyWith(outputOverride: value),
                  );
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<ScoreActivation>(
                isExpanded: true,
                initialValue: _settings.scoreActivation,
                decoration: const InputDecoration(
                  labelText: 'Score activation',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: ScoreActivation.auto,
                    child: Text('Auto-detect'),
                  ),
                  DropdownMenuItem(
                    value: ScoreActivation.probabilities,
                    child: Text('Already probabilities'),
                  ),
                  DropdownMenuItem(
                    value: ScoreActivation.logits,
                    child: Text('Apply sigmoid'),
                  ),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(
                    () =>
                        _settings = _settings.copyWith(scoreActivation: value),
                  );
                },
              ),
              const SizedBox(height: 12),
              Text(
                'Changing settings restarts the detector and reruns the current image.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_settings),
          child: const Text('Save'),
        ),
      ],
    );
  }

  Widget _slider({
    required String label,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required String display,
    required ValueChanged<double> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label)),
            const SizedBox(width: 12),
            Text(display, style: Theme.of(context).textTheme.labelLarge),
          ],
        ),
        Slider(
          value: value,
          min: min,
          max: max,
          divisions: divisions,
          label: display,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
