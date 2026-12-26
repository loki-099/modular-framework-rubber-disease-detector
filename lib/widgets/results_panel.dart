import 'package:flutter/material.dart';

import '../models/model_config.dart';
import '../services/detection_decoder.dart';
import '../theme/app_theme.dart';

/// Displays total detections, per-class counts, active model/backend,
/// latency metrics, and optional processing FPS.
class ResultsPanel extends StatelessWidget {
  const ResultsPanel({
    super.key,
    required this.model,
    required this.acceleratorLabel,
    required this.result,
    this.fps,
    this.fpsLabel = 'FPS',
    this.emptyMessage = 'Run detection to inspect leaflet counts and timing.',
    this.compact = false,
  });

  final ModelConfig? model;
  final String acceleratorLabel;
  final DetectionResult? result;
  final double? fps;
  final String fpsLabel;
  final String emptyMessage;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final currentResult = result;
    final counts = _countByClass(currentResult, model);
    final total = currentResult?.detections.length ?? 0;
    final inferenceMs = currentResult == null
        ? '—'
        : '${(currentResult.inferenceMicros / 1000).toStringAsFixed(1)} ms';
    final totalMs = currentResult == null
        ? null
        : ((currentResult.preprocessMicros +
                      currentResult.inferenceMicros +
                      currentResult.decodeMicros) /
                  1000)
              .toStringAsFixed(1);

    return Container(
      padding: EdgeInsets.all(compact ? 12 : 14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Detection results',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              _BackendBadge(label: acceleratorLabel),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  label: 'Total',
                  value: currentResult == null ? '—' : '$total',
                  highlight: total > 0,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricTile(label: 'Inference', value: inferenceMs),
              ),
              if (fps != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: _MetricTile(
                    label: fpsLabel,
                    value: fps!.toStringAsFixed(1),
                  ),
                ),
              ] else if (totalMs != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: _MetricTile(label: 'Pipeline', value: '$totalMs ms'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          if (currentResult == null)
            Text(
              emptyMessage,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
            )
          else if (counts.isEmpty)
            Text(
              'No objects above confidence threshold.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final entry in counts)
                  _ClassCountPill(
                    classId: entry.classId,
                    label: entry.label,
                    count: entry.count,
                  ),
              ],
            ),
          if (!compact && model != null) ...[
            const SizedBox(height: 10),
            const Divider(),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.memory,
                  size: 14,
                  color: colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${model!.displayName}  ·  ${model!.headLabel}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  List<_ClassCountEntry> _countByClass(
    DetectionResult? result,
    ModelConfig? model,
  ) {
    if (result == null || result.detections.isEmpty) return const [];
    final tally = <int, int>{};
    for (final detection in result.detections) {
      tally[detection.cls] = (tally[detection.cls] ?? 0) + 1;
    }
    final entries =
        tally.entries
            .map(
              (entry) => _ClassCountEntry(
                classId: entry.key,
                label: model?.labelFor(entry.key) ?? 'Class ${entry.key}',
                count: entry.value,
              ),
            )
            .toList()
          ..sort((a, b) {
            final byCount = b.count.compareTo(a.count);
            return byCount != 0 ? byCount : a.classId.compareTo(b.classId);
          });
    return entries;
  }
}

class _ClassCountEntry {
  const _ClassCountEntry({
    required this.classId,
    required this.label,
    required this.count,
  });

  final int classId;
  final String label;
  final int count;
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: highlight ? AppTheme.forestContainer : AppTheme.surfaceSubtle,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: highlight
                  ? AppTheme.onForestContainer
                  : colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: kTabularFigures,
              color: highlight
                  ? AppTheme.onForestContainer
                  : colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _ClassCountPill extends StatelessWidget {
  const _ClassCountPill({
    required this.classId,
    required this.label,
    required this.count,
  });

  final int classId;
  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.colorForClass(classId, label);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '$count',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: kTabularFigures,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _BackendBadge extends StatelessWidget {
  const _BackendBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppTheme.surfaceSubtle,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: AppTheme.inkPrimary,
        ),
      ),
    );
  }
}
