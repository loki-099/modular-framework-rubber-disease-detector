import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/model_config.dart';
import 'model_inspector.dart';

class ModelRepository {
  ModelRepository({Directory? modelRoot}) : _modelRootOverride = modelRoot;

  static const _libraryKey = 'detector.models';
  static const _activeModelKey = 'detector.activeModel';
  static const _legacyModelKey = 'detector.model';
  static const _settingsKey = 'detector.settings';

  final Directory? _modelRootOverride;

  Future<List<ModelConfig>> loadLibrary() async {
    final prefs = await SharedPreferences.getInstance();
    final library = await _readLibrary(prefs);
    if (!prefs.containsKey(_libraryKey)) {
      final migrated = await _migrateLegacyModel(prefs);
      if (migrated != null) return [migrated];
      return library;
    }

    final hydrated = <ModelConfig>[];
    var changed = false;
    for (final model in library) {
      if (!await File(model.modelPath).exists()) {
        changed = true;
        continue;
      }

      var updated = model;
      final labelsPath = model.labelsPath;
      if (labelsPath != null) {
        final labelsFile = File(labelsPath);
        if (await labelsFile.exists()) {
          final labels = await _readLabels(labelsFile);
          if (labels.isNotEmpty && !_sameLabels(labels, model.labels)) {
            updated = model.copyWith(labels: labels);
            changed = true;
          }
        } else {
          updated = model.copyWith(clearLabels: true);
          changed = true;
        }
      }
      hydrated.add(updated);
    }

    if (changed) await _saveLibrary(prefs, hydrated);
    final activePath = prefs.getString(_activeModelKey);
    if (activePath != null &&
        !hydrated.any((model) => model.modelPath == activePath)) {
      await prefs.remove(_activeModelKey);
    }
    return hydrated;
  }

  Future<String?> loadActiveModelPath() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_activeModelKey);
  }

  Future<void> setActiveModel(ModelConfig? model) async {
    final prefs = await SharedPreferences.getInstance();
    if (model == null) {
      await prefs.remove(_activeModelKey);
    } else {
      await prefs.setString(_activeModelKey, model.modelPath);
    }
  }

  Future<ModelConfig?> importModel() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['tflite', 'lite', 'bin'],
    );
    if (picked == null) return null;
    final sourcePath = picked.path;
    if (sourcePath == null) {
      throw const FileSystemException('Could not access the selected file.');
    }
    return addModelFile(sourcePath: sourcePath, displayName: picked.name);
  }

  Future<ModelConfig> addModelFile({
    required String sourcePath,
    required String displayName,
  }) async {
    final root = await _modelDirectory();
    final directory = Directory(
      p.join(root.path, _newModelDirectory(displayName)),
    );
    await directory.create(recursive: true);
    final temporary = File(p.join(directory.path, 'model.tflite.tmp'));
    final destination = File(p.join(directory.path, 'model.tflite'));

    try {
      await File(sourcePath).copy(temporary.path);
      final inspected = await ModelInspector.inspect(
        modelPath: temporary.path,
        displayName: displayName,
      );
      await temporary.rename(destination.path);
      final config = inspected.copyWith(modelPath: destination.path);
      await upsertModel(config);
      return config;
    } catch (_) {
      if (await temporary.exists()) await temporary.delete();
      if (await directory.exists()) await directory.delete(recursive: true);
      rethrow;
    }
  }

  Future<ModelConfig?> importLabels(ModelConfig model) async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['txt', 'labels'],
    );
    if (picked == null) return null;
    final sourcePath = picked.path;
    if (sourcePath == null) {
      throw const FileSystemException('Could not access the selected file.');
    }
    return attachLabelsFile(model, sourcePath);
  }

  Future<ModelConfig> attachLabelsFile(
    ModelConfig model,
    String sourcePath,
  ) async {
    final labels = await _readLabels(File(sourcePath));
    if (labels.isEmpty) {
      throw const FormatException('The selected labels file is empty.');
    }

    final directory = Directory(p.dirname(model.modelPath));
    if (!await directory.exists()) await directory.create(recursive: true);
    final destination = File(p.join(directory.path, 'labels.txt'));
    await File(sourcePath).copy(destination.path);

    final hasObjectness =
        model.head == DetectionHead.yoloRaw &&
        model.channels == labels.length + 5;
    final updated = model.copyWith(
      labels: labels,
      labelsPath: destination.path,
      hasObjectness: hasObjectness,
    );
    await upsertModel(updated);
    return updated;
  }

  Future<void> upsertModel(ModelConfig model) async {
    final prefs = await SharedPreferences.getInstance();
    final library = await _readLibrary(prefs);
    final index = library.indexWhere(
      (entry) => entry.modelPath == model.modelPath,
    );
    if (index >= 0) {
      library[index] = model;
    } else {
      library.add(model);
    }
    await _saveLibrary(prefs, library);
  }

  Future<void> deleteModel(ModelConfig model) async {
    final prefs = await SharedPreferences.getInstance();
    final library = await _readLibrary(prefs);
    library.removeWhere((entry) => entry.modelPath == model.modelPath);
    await _saveLibrary(prefs, library);
    if (prefs.getString(_activeModelKey) == model.modelPath) {
      await prefs.remove(_activeModelKey);
    }
    await _deleteModelFiles(model);
  }

  Future<DetectorSettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = prefs.getString(_settingsKey);
    if (encoded == null) return const DetectorSettings();
    try {
      return DetectorSettings.decode(encoded);
    } catch (_) {
      return const DetectorSettings();
    }
  }

  Future<void> saveSettings(DetectorSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, settings.encode());
  }

  Future<ModelConfig?> _migrateLegacyModel(SharedPreferences prefs) async {
    final encoded = prefs.getString(_legacyModelKey);
    if (encoded == null) return null;
    try {
      var config = ModelConfig.decode(encoded);
      if (!await File(config.modelPath).exists()) {
        await prefs.remove(_legacyModelKey);
        return null;
      }
      final labelsPath = config.labelsPath;
      if (labelsPath != null && await File(labelsPath).exists()) {
        final labels = await _readLabels(File(labelsPath));
        if (labels.isNotEmpty) config = config.copyWith(labels: labels);
      }
      await _saveLibrary(prefs, [config]);
      await prefs.setString(_activeModelKey, config.modelPath);
      await prefs.remove(_legacyModelKey);
      return config;
    } catch (_) {
      await prefs.remove(_legacyModelKey);
      return null;
    }
  }

  Future<List<ModelConfig>> _readLibrary(SharedPreferences prefs) async {
    final encoded = prefs.getString(_libraryKey);
    if (encoded == null) return [];
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! List) return [];
      return [
        for (final raw in decoded)
          if (raw is Map) ModelConfig.fromJson(Map<String, dynamic>.from(raw)),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveLibrary(
    SharedPreferences prefs,
    List<ModelConfig> library,
  ) async {
    await prefs.setString(
      _libraryKey,
      jsonEncode([for (final model in library) model.toJson()]),
    );
  }

  Future<void> _deleteModelFiles(ModelConfig model) async {
    final root = await _modelDirectory();
    final parent = Directory(p.dirname(model.modelPath));
    final rootPath = p.normalize(root.path);
    final parentPath = p.normalize(parent.path);
    if (parentPath != rootPath && p.isWithin(rootPath, parentPath)) {
      if (await parent.exists()) await parent.delete(recursive: true);
      return;
    }

    final modelFile = File(model.modelPath);
    if (await modelFile.exists()) await modelFile.delete();
    final labelsPath = model.labelsPath;
    if (labelsPath != null) {
      final labelsFile = File(labelsPath);
      if (await labelsFile.exists()) await labelsFile.delete();
    }
  }

  Future<Directory> _modelDirectory() async {
    final override = _modelRootOverride;
    if (override != null) {
      if (!await override.exists()) await override.create(recursive: true);
      return override;
    }
    final support = await getApplicationSupportDirectory();
    final directory = Directory(p.join(support.path, 'models'));
    if (!await directory.exists()) await directory.create(recursive: true);
    return directory;
  }

  Future<List<String>> _readLabels(File file) async {
    final lines = await file.readAsLines();
    return lines
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);
  }

  String _newModelDirectory(String displayName) {
    final base = p.basenameWithoutExtension(displayName);
    final sanitized = base
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final name = sanitized.isEmpty ? 'model' : sanitized;
    return '${name}_${DateTime.now().microsecondsSinceEpoch}';
  }

  bool _sameLabels(List<String> first, List<String> second) {
    if (first.length != second.length) return false;
    for (var i = 0; i < first.length; i++) {
      if (first[i] != second[i]) return false;
    }
    return true;
  }
}
