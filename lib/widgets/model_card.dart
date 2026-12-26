import 'package:flutter/material.dart';

import '../models/model_config.dart';
import '../theme/app_theme.dart';

class ModelCard extends StatelessWidget {
  const ModelCard({
    super.key,
    required this.model,
    required this.loading,
    required this.acceleratorLabel,
    required this.onOpenLibrary,
    required this.onOpenSettings,
  });

  final ModelConfig? model;
  final bool loading;
  final String acceleratorLabel;
  final VoidCallback onOpenLibrary;
  final VoidCallback onOpenSettings;

  bool _isFp32(ModelConfig config) =>
      config.inputType.toLowerCase() == 'float32' &&
      config.outputType.toLowerCase() == 'float32';

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final current = model;
    final fp32 = current == null ? true : _isFp32(current);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: current == null
              ? AppTheme.borderLight
              : AppTheme.forestPrimary.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: current == null
                      ? AppTheme.surfaceSubtle
                      : AppTheme.forestContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  current == null
                      ? Icons.model_training_outlined
                      : Icons.check_circle_outline,
                  size: 20,
                  color: current == null
                      ? colorScheme.onSurfaceVariant
                      : AppTheme.forestPrimary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Detection model',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      current == null
                          ? 'No model selected. Open the model library to add one.'
                          : current.displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: current == null
                            ? colorScheme.onSurfaceVariant
                            : colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              if (loading)
                const Padding(
                  padding: EdgeInsets.only(left: 8, top: 4),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
            ],
          ),
          if (current != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _SpecTag(
                  label:
                      '${current.inputWidth}x${current.inputHeight} '
                      '${current.inputLayoutLabel}',
                ),
                _SpecTag(label: current.headLabel),
                _SpecTag(label: acceleratorLabel, emphasized: true),
                _SpecTag(
                  label: fp32
                      ? 'FP32'
                      : '${current.inputType}/${current.outputType}',
                  warning: !fp32,
                ),
                _SpecTag(
                  label: current.labels.isEmpty
                      ? 'No labels'
                      : '${current.labels.length} labels',
                ),
                if (current.metadataFound) const _SpecTag(label: 'metadata'),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: loading ? null : onOpenLibrary,
                  icon: const Icon(Icons.library_books_outlined, size: 18),
                  label: Text(
                    current == null ? 'Model library' : 'Manage library',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                onPressed: onOpenSettings,
                icon: const Icon(Icons.tune, size: 20),
                tooltip: 'Detection settings',
                style: IconButton.styleFrom(
                  side: const BorderSide(color: AppTheme.borderLight),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  minimumSize: const Size(44, 44),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SpecTag extends StatelessWidget {
  const _SpecTag({
    required this.label,
    this.emphasized = false,
    this.warning = false,
  });

  final String label;
  final bool emphasized;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final bg = warning
        ? AppTheme.warningBg
        : emphasized
        ? AppTheme.forestContainer
        : AppTheme.surfaceSubtle;
    final border = warning
        ? AppTheme.warningBorder
        : emphasized
        ? AppTheme.forestPrimary.withValues(alpha: 0.25)
        : AppTheme.borderLight;
    final fg = warning
        ? AppTheme.warningFg
        : emphasized
        ? AppTheme.onForestContainer
        : AppTheme.inkPrimary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: fg,
          fontWeight: FontWeight.w600,
          fontFeatures: kTabularFigures,
        ),
      ),
    );
  }
}
