import 'package:flutter/material.dart';

import 'models/model_config.dart';
import 'services/model_repository.dart';

enum _ModelAction { use, labels, delete }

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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.folder_open,
                size: 64,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 12),
              Text(
                'No models in library',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                'Add a YOLO .tflite model to use it for detection.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _busy ? null : _addModel,
                icon: const Icon(Icons.add),
                label: const Text('Add model'),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      itemCount: _models.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final model = _models[index];
        return _buildModelTile(context, model);
      },
    );
  }

  Widget _buildModelTile(BuildContext context, ModelConfig model) {
    final selected = model.modelPath == _activePath;
    final colorScheme = Theme.of(context).colorScheme;
    final labelText = model.labels.isEmpty
        ? 'No labels'
        : '${model.labels.length} labels';

    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: _busy ? null : () => _selectModel(model),
        leading: Icon(
          selected ? Icons.check_circle : Icons.radio_button_unchecked,
          color: selected ? colorScheme.primary : colorScheme.onSurfaceVariant,
        ),
        title: Text(
          model.displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            '${model.inputWidth}x${model.inputHeight} '
            '${model.inputLayoutLabel}  |  ${model.headLabel}  |  $labelText',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        trailing: PopupMenuButton<_ModelAction>(
          enabled: !_busy,
          tooltip: 'Model actions',
          onSelected: (action) {
            switch (action) {
              case _ModelAction.use:
                _selectModel(model);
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
            PopupMenuItem(
              value: _ModelAction.labels,
              child: Text(
                model.labels.isEmpty ? 'Pair labels.txt' : 'Replace labels.txt',
              ),
            ),
            const PopupMenuItem(
              value: _ModelAction.delete,
              child: Text('Delete'),
            ),
          ],
        ),
      ),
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
    _showMessage('Added and activated ${added.displayName}.');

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
