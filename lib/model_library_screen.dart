import 'package:flutter/material.dart';

import 'models/model_config.dart';
import 'services/model_repository.dart';
import 'theme/app_theme.dart';

enum _ModelAction { use, details, labels, delete }

class ModelLibraryScreen extends StatefulWidget {
  const ModelLibraryScreen({
    super.key,
    required this.repository,
    required this.initialModels,
    required this.initialActivePath,
  });

  final ModelRepository repository;
  final List<ModelConfig> initialModels;
  final String? initialActivePath;

  @override
  State<ModelLibraryScreen> createState() => _ModelLibraryScreenState();
}

class _ModelLibraryScreenState extends State<ModelLibraryScreen> {
  late List<ModelConfig> _models;
  String? _activePath;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _models = List.of(widget.initialModels);
    _activePath = widget.initialActivePath;
  }

  bool _isFp32(ModelConfig model) =>
      model.inputType.toLowerCase() == 'float32' &&
      model.outputType.toLowerCase() == 'float32';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Model library')),
      body: Column(
        children: [
          if (_busy) const LinearProgressIndicator(),
          Expanded(child: _buildBody(context)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _addModel,
        icon: const Icon(Icons.add),
        label: const Text('Add model'),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_models.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.surfaceLight,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.borderLight),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: AppTheme.forestContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.folder_open,
                    size: 28,
                    color: AppTheme.forestPrimary,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'No models in library',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Import an FP32 YOLO .tflite model and optional labels.txt to run detection without rebuilding.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _busy ? null : _addModel,
                  icon: const Icon(Icons.add),
                  label: const Text('Add model'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      itemCount: _models.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final model = _models[index];
        return _buildModelTile(context, model);
      },
    );
  }

  Widget _buildModelTile(BuildContext context, ModelConfig model) {
    final selected = model.modelPath == _activePath;
    final colorScheme = Theme.of(context).colorScheme;
    final fp32 = _isFp32(model);
    final labelText = model.labels.isEmpty
        ? 'No labels'
        : '${model.labels.length} labels';

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? AppTheme.forestPrimary : AppTheme.borderLight,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: _busy ? null : () => _selectModel(model),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  selected ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: selected
                      ? AppTheme.forestPrimary
                      : colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      model.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${model.inputWidth}x${model.inputHeight} '
                      '${model.inputLayoutLabel}  ·  ${model.headLabel}  ·  $labelText',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontFeatures: kTabularFigures,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (selected)
                          const _Tag(label: 'Active', positive: true),
                        _Tag(
                          label: fp32
                              ? 'FP32'
                              : 'Non-FP32 (${model.inputType}/${model.outputType})',
                          warning: !fp32,
                        ),
                        if (model.metadataFound) const _Tag(label: 'Metadata'),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<_ModelAction>(
                enabled: !_busy,
                tooltip: 'Model actions',
                onSelected: (action) {
                  switch (action) {
                    case _ModelAction.use:
                      _selectModel(model);
                    case _ModelAction.details:
                      _showModelDetails(model);
                    case _ModelAction.labels:
                      _pairLabels(model);
                    case _ModelAction.delete:
                      _deleteModel(model);
                  }
                },
                itemBuilder: (context) => [
                  if (!selected)
                    const PopupMenuItem(
                      value: _ModelAction.use,
                      child: Text('Use model'),
                    ),
                  const PopupMenuItem(
                    value: _ModelAction.details,
                    child: Text('Model details'),
                  ),
                  PopupMenuItem(
                    value: _ModelAction.labels,
                    child: Text(
                      model.labels.isEmpty
                          ? 'Pair labels.txt'
                          : 'Replace labels.txt',
                    ),
                  ),
                  const PopupMenuItem(
                    value: _ModelAction.delete,
                    child: Text('Delete'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showModelDetails(ModelConfig model) {
    final fp32 = _isFp32(model);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppTheme.surfaceLight,
      builder: (context) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  model.displayName,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                if (!fp32) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.warningBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.warningBorder),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          size: 18,
                          color: AppTheme.warningFg,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Quantized tensor detected (${model.inputType} / ${model.outputType}). FP32 models are recommended for this framework.',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.warningFg,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                _DetailRow(
                  label: 'Input tensor',
                  value:
                      '${model.inputWidth}x${model.inputHeight} · ${model.inputLayoutLabel} · ${model.inputType}',
                ),
                _DetailRow(
                  label: 'Output tensor',
                  value:
                      '${model.channels}ch × ${model.anchors} · ${model.channelMajor ? 'channel-major' : 'anchor-major'} · ${model.outputType}',
                ),
                _DetailRow(label: 'Detection head', value: model.headLabel),
                _DetailRow(
                  label: 'Objectness channel',
                  value: model.hasObjectness ? 'Yes' : 'No',
                ),
                _DetailRow(
                  label: 'Embedded metadata',
                  value: model.metadataFound ? 'Found (${model.task})' : 'None',
                ),
                _DetailRow(
                  label: 'Classes (${model.labels.length})',
                  value: model.labels.isEmpty
                      ? 'No labels paired'
                      : model.labels.join(', '),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _selectModel(ModelConfig model) async {
    if (_busy || model.modelPath == _activePath) return;
    try {
      await widget.repository.setActiveModel(model);
      if (!mounted) return;
      setState(() => _activePath = model.modelPath);
      _showMessage('Activated ${model.displayName}.');
    } catch (error) {
      if (mounted) _showError('Could not activate model: $error');
    }
  }

  Future<void> _addModel() async {
    if (_busy) return;
    setState(() => _busy = true);
    ModelConfig? imported;
    try {
      imported = await widget.repository.importModel();
    } catch (error) {
      if (mounted) _showError('Could not add model: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }

    if (!mounted || imported == null) return;
    final added = imported;
    try {
      await widget.repository.setActiveModel(added);
    } catch (error) {
      if (mounted) _showError('Model added, but could not activate it: $error');
    }
    if (!mounted) return;
    setState(() {
      _models = [..._models, added];
      _activePath = added.modelPath;
    });
    if (!_isFp32(added)) {
      _showMessage(
        'Added ${added.displayName} (non-FP32 warning: ${added.inputType}/${added.outputType}).',
      );
    } else {
      _showMessage('Added and activated ${added.displayName}.');
    }

    final pair = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Pair labels?'),
        content: Text('Add a labels.txt file for ${added.displayName} now?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Choose labels.txt'),
          ),
        ],
      ),
    );
    if (!mounted || pair != true) return;
    await _pairLabels(added);
  }

  Future<void> _pairLabels(ModelConfig model) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final updated = await widget.repository.importLabels(model);
      if (!mounted || updated == null) return;
      setState(() {
        final index = _models.indexWhere(
          (entry) => entry.modelPath == updated.modelPath,
        );
        if (index >= 0) {
          _models[index] = updated;
        } else {
          _models.add(updated);
        }
      });
      _showMessage('Paired ${updated.labels.length} labels.');
    } catch (error) {
      if (mounted) _showError('Could not pair labels: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteModel(ModelConfig model) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete model?'),
        content: Text(
          '${model.displayName} and its paired labels will be removed from '
          'this app.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await widget.repository.deleteModel(model);
      if (!mounted) return;
      setState(() {
        _models.removeWhere((entry) => entry.modelPath == model.modelPath);
        if (_activePath == model.modelPath) _activePath = null;
      });
      _showMessage('Deleted ${model.displayName}.');
    } catch (error) {
      if (mounted) _showError('Could not delete model: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _Tag extends StatelessWidget {
  const _Tag({
    required this.label,
    this.positive = false,
    this.warning = false,
  });

  final String label;
  final bool positive;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final bg = warning
        ? AppTheme.warningBg
        : positive
        ? AppTheme.forestContainer
        : AppTheme.surfaceSubtle;
    final fg = warning
        ? AppTheme.warningFg
        : positive
        ? AppTheme.onForestContainer
        : AppTheme.inkMuted;
    final border = warning
        ? AppTheme.warningBorder
        : positive
        ? AppTheme.forestPrimary.withValues(alpha: 0.28)
        : AppTheme.borderLight;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 132,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppTheme.inkMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(fontFeatures: kTabularFigures),
            ),
          ),
        ],
      ),
    );
  }
}
