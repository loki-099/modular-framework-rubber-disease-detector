import 'package:flutter/material.dart';

import '../models/model_config.dart';
import '../theme/app_theme.dart';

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
    final colorScheme = Theme.of(context).colorScheme;

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
      actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      title: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppTheme.forestContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.tune,
              size: 18,
              color: AppTheme.forestPrimary,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Detection settings',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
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
                decoration: InputDecoration(
                  labelText: 'Inference accelerator',
                  filled: true,
                  fillColor: AppTheme.surfaceSubtle,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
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
                'XNNPACK is primary. GPU falls back to XNNPACK when unsupported.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Material(
                color: AppTheme.surfaceSubtle,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: AppTheme.borderLight),
                ),
                clipBehavior: Clip.antiAlias,
                child: Theme(
                  data: Theme.of(
                    context,
                  ).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                    childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    title: Text(
                      'Advanced',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      'Normalization and output overrides',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    children: [
                      const SizedBox(height: 4),
                      DropdownButtonFormField<NormalizationPreset>(
                        isExpanded: true,
                        initialValue: _settings.normalization,
                        decoration: InputDecoration(
                          labelText: 'Input normalization',
                          filled: true,
                          fillColor: AppTheme.surfaceLight,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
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
                            () => _settings = _settings.copyWith(
                              normalization: value,
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<OutputOverride>(
                        isExpanded: true,
                        initialValue: _settings.outputOverride,
                        decoration: InputDecoration(
                          labelText: 'Output format',
                          filled: true,
                          fillColor: AppTheme.surfaceLight,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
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
                            () => _settings = _settings.copyWith(
                              outputOverride: value,
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<ScoreActivation>(
                        isExpanded: true,
                        initialValue: _settings.scoreActivation,
                        decoration: InputDecoration(
                          labelText: 'Score activation',
                          filled: true,
                          fillColor: AppTheme.surfaceLight,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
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
                            () => _settings = _settings.copyWith(
                              scoreActivation: value,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Saving applies settings across image, video, and live feeds.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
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
            Expanded(
              child: Text(
                label,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
              ),
            ),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: AppTheme.forestContainer,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                display,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: kTabularFigures,
                  color: AppTheme.onForestContainer,
                ),
              ),
            ),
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
