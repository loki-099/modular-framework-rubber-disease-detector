import 'package:flutter/material.dart';

import '../models/model_config.dart';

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

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final current = model;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                current == null
                    ? Icons.model_training_outlined
                    : Icons.check_circle_outline,
                color: current == null
                    ? colorScheme.onSurfaceVariant
                    : colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Detection model',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      current == null
                          ? 'No model selected. Open the model library to add one.'
                          : current.displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              if (loading)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          if (current != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _Chip(
                  label:
                      '${current.inputWidth}x${current.inputHeight} '
                      '${current.inputLayoutLabel}',
                ),
                _Chip(label: current.headLabel),
                _Chip(label: acceleratorLabel),
                _Chip(
                  label: current.labels.isEmpty
                      ? 'No labels'
                      : '${current.labels.length} labels',
                ),
                if (current.metadataFound) const _Chip(label: 'metadata'),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.tonalIcon(
                onPressed: loading ? null : onOpenLibrary,
                icon: const Icon(Icons.library_books_outlined, size: 18),
                label: Text(
                  current == null ? 'Model library' : 'Manage library',
                ),
              ),
              IconButton(
                onPressed: onOpenSettings,
                icon: const Icon(Icons.tune),
                tooltip: 'Detection settings',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(label, style: Theme.of(context).textTheme.labelSmall),
    );
  }
}
