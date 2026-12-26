import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'camera_screen.dart';
import 'model_library_screen.dart';
import 'models/model_config.dart';
import 'services/detection_decoder.dart';
import 'services/detection_isolate.dart';
import 'services/image_frame.dart';
import 'services/model_repository.dart';
import 'video_inference_screen.dart';
import 'widgets/detection_overlay.dart';
import 'widgets/model_card.dart';
import 'widgets/settings_dialog.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LiteRT Test',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ImagePicker _imagePicker = ImagePicker();
  final ModelRepository _repository = ModelRepository();
  XFile? _selectedImage;
  List<ModelConfig> _library = const [];
  ModelConfig? _model;
  DetectorSettings _settings = const DetectorSettings();
  DetectionIsolate? _detector;
  DetectionResult? _imageResult;
  String? _inferenceError;
  bool _isPicking = false;
  bool _pickingVideo = false;
  bool _loadingSettings = true;
  bool _runningInference = false;

  @override
  void initState() {
    super.initState();
    _loadSavedState();
  }

  @override
  void dispose() {
    unawaited(_detector?.dispose());
    _detector = null;
    super.dispose();
  }

  Future<void> _loadSavedState() async {
    final settings = await _repository.loadSettings();
    final library = await _repository.loadLibrary();
    final activePath = await _repository.loadActiveModelPath();
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _library = library;
      _model = _findModel(library, activePath);
      _loadingSettings = false;
    });
  }

  ModelConfig? _findModel(List<ModelConfig> library, String? modelPath) {
    if (modelPath == null) return null;
    for (final model in library) {
      if (model.modelPath == modelPath) return model;
    }
    return null;
  }

  Future<void> _pickFromGallery() async {
    if (_isPicking || _runningInference) return;
    setState(() {
      _isPicking = true;
      _pickingVideo = false;
    });
    XFile? image;
    try {
      image = await _imagePicker.pickImage(source: ImageSource.gallery);
    } catch (error) {
      if (!mounted) return;
      _showError('Could not open the gallery: $error');
    } finally {
      if (mounted) {
        setState(() {
          _isPicking = false;
          _pickingVideo = false;
        });
      }
    }
    if (!mounted || image == null) return;
    setState(() {
      _selectedImage = image;
      _imageResult = null;
      _inferenceError = null;
    });
    await _runImageInference(image);
  }

  Future<void> _pickVideo() async {
    if (_isPicking || _runningInference) return;
    final model = _model;
    if (model == null) {
      _showError('Select a model to run detection on a video.');
      return;
    }

    setState(() {
      _isPicking = true;
      _pickingVideo = true;
    });
    XFile? picked;
    try {
      picked = await _imagePicker.pickVideo(source: ImageSource.gallery);
    } catch (error) {
      if (!mounted) return;
      _showError('Could not open the gallery: $error');
    } finally {
      if (mounted) {
        setState(() {
          _isPicking = false;
          _pickingVideo = false;
        });
      }
    }
    if (!mounted) return;
    final video = picked;
    if (video == null) return;

    await _resetDetector();
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => VideoInferenceScreen(
          video: video,
          model: model,
          settings: _settings,
        ),
      ),
    );
  }

  Future<DetectionIsolate?> _ensureDetector() async {
    final model = _model;
    if (model == null) return null;
    final existing = _detector;
    if (existing != null) return existing;

    final config = effectiveModelConfig(model, _settings);
    final detector = await DetectionIsolate.start(
      config: config,
      settings: _settings,
    );
    _detector = detector;
    return detector;
  }

  Future<void> _resetDetector() async {
    final detector = _detector;
    _detector = null;
    await detector?.dispose();
  }

  Future<void> _runImageInference(XFile image) async {
    if (_runningInference) return;
    if (_model == null) {
      if (!mounted) return;
      setState(() {
        _inferenceError = 'Select a model to run detection on this image.';
      });
      return;
    }

    setState(() {
      _runningInference = true;
      _imageResult = null;
      _inferenceError = null;
    });

    try {
      final detector = await _ensureDetector();
      if (detector == null) {
        throw StateError('No detection model is loaded.');
      }
      final frame = await cameraFrameFromImageFile(image);
      final result = await detector.detect(frame);
      if (!mounted) return;
      if (result == null) {
        throw StateError('The detector is busy. Try again.');
      }
      setState(() => _imageResult = result);
    } catch (error) {
      if (!mounted) return;
      setState(() => _inferenceError = 'Could not run inference: $error');
    } finally {
      if (mounted) setState(() => _runningInference = false);
    }
  }

  Future<void> _openModelLibrary() async {
    if (_runningInference) return;
    final previousPath = _model?.modelPath;
    await _resetDetector();
    if (!mounted) return;

    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ModelLibraryScreen(
          repository: _repository,
          initialModels: _library,
          initialActivePath: _model?.modelPath,
        ),
      ),
    );
    if (!mounted) return;

    final library = await _repository.loadLibrary();
    final activePath = await _repository.loadActiveModelPath();
    final active = _findModel(library, activePath);
    final changed = previousPath != active?.modelPath;
    setState(() {
      _library = library;
      _model = active;
      if (changed) {
        _imageResult = null;
        _inferenceError = null;
      }
    });

    if (changed && active != null) {
      final image = _selectedImage;
      if (image != null) await _runImageInference(image);
    }
  }

  Future<void> _openSettings() async {
    if (_runningInference) return;
    final result = await showDialog<DetectorSettings>(
      context: context,
      builder: (_) => DetectorSettingsDialog(settings: _settings),
    );
    if (result == null) return;
    await _repository.saveSettings(result);
    await _resetDetector();
    if (!mounted) return;
    setState(() => _settings = result);
    final image = _selectedImage;
    if (image != null) await _runImageInference(image);
  }

  Future<void> _openCamera() async {
    if (_runningInference) return;
    await _resetDetector();
    if (!mounted) return;
    final photo = await Navigator.of(context).push<XFile>(
      MaterialPageRoute(
        builder: (_) => CameraScreen(model: _model, settings: _settings),
      ),
    );
    if (!mounted) return;
    if (photo != null) {
      setState(() {
        _selectedImage = photo;
        _imageResult = null;
        _inferenceError = null;
      });
      await _runImageInference(photo);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('LiteRT Test'),
        backgroundColor: colorScheme.inversePrimary,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ModelCard(
                model: _model,
                loading: _loadingSettings || _runningInference,
                acceleratorLabel: _settings.accelerator.label,
                onOpenLibrary: _openModelLibrary,
                onOpenSettings: _openSettings,
              ),
              const SizedBox(height: 16),
              AspectRatio(aspectRatio: 4 / 3, child: _buildPreview(context)),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _runningInference ? null : _openCamera,
                icon: const Icon(Icons.camera_alt),
                label: const Text('Live Camera Feed'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _isPicking || _runningInference
                    ? null
                    : _pickFromGallery,
                icon: _isPicking && !_pickingVideo
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.photo_library),
                label: const Text('Upload from Gallery'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _isPicking || _runningInference ? null : _pickVideo,
                icon: _pickingVideo
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.video_library),
                label: const Text('Detect in Video'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreview(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final image = _selectedImage;
    final result = _imageResult;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (image == null)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.image_outlined,
                    size: 64,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'No image selected',
                    style: TextStyle(color: colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            )
          else
            Image.file(
              File(image.path),
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) => Center(
                child: Text(
                  'Could not load the selected image',
                  style: TextStyle(color: colorScheme.onSurfaceVariant),
                ),
              ),
            ),
          if (image != null)
            DetectionOverlay(
              detections: result?.detections ?? const [],
              sourceWidth: result?.sourceWidth ?? 0,
              sourceHeight: result?.sourceHeight ?? 0,
              labels: _model?.labels ?? const [],
              mirror: false,
              fit: BoxFit.contain,
            ),
          if (image != null)
            Positioned(top: 8, left: 8, right: 8, child: _buildImageStatus()),
        ],
      ),
    );
  }

  Widget _buildImageStatus() {
    final result = _imageResult;
    final String text;
    final IconData icon;
    final Color color;

    if (_runningInference) {
      text = 'Running inference...';
      icon = Icons.hourglass_top;
      color = Colors.white;
    } else if (_inferenceError != null) {
      text = _inferenceError!;
      icon = Icons.error_outline;
      color = Colors.orangeAccent;
    } else if (_model == null) {
      text = 'Select a model to run detection on this image.';
      icon = Icons.info_outline;
      color = Colors.white;
    } else if (result != null) {
      final inferenceMs = (result.inferenceMicros / 1000).toStringAsFixed(1);
      text = '${result.detections.length} objects  |  $inferenceMs ms';
      icon = Icons.radar;
      color = Colors.white;
    } else {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          if (_runningInference)
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          else
            Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: color, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
