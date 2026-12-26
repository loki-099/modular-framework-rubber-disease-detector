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
import 'theme/app_theme.dart';
import 'uav_stream_screen.dart';
import 'video_inference_screen.dart';
import 'widgets/detection_overlay.dart';
import 'widgets/model_card.dart';
import 'widgets/results_panel.dart';
import 'widgets/settings_dialog.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rubber Leaf Detector',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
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

  Future<void> _openUavStream() async {
    if (_runningInference) return;
    await _resetDetector();
    if (!mounted) return;
    final switchToCamera = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (routeContext) => UavStreamScreen(
          model: _model,
          settings: _settings,
          onOpenLocalCamera: () => Navigator.of(routeContext).pop(true),
        ),
      ),
    );
    if (!mounted) return;
    if (switchToCamera == true) {
      await _openCamera();
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Rubber Leaf Detector'),
        actions: [
          IconButton(
            onPressed: _runningInference ? null : _openSettings,
            icon: const Icon(Icons.tune),
            tooltip: 'Settings',
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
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
              const SizedBox(height: 14),
              _buildSourceGrid(context),
              const SizedBox(height: 14),
              AspectRatio(aspectRatio: 4 / 3, child: _buildPreview(context)),
              const SizedBox(height: 14),
              ResultsPanel(
                model: _model,
                acceleratorLabel: _settings.accelerator.label,
                result: _imageResult,
                emptyMessage: _selectedImage == null
                    ? 'Select an image, video, or live feed to inspect leaflet detections.'
                    : 'Run inference with an active model to see per-class counts.',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSourceGrid(BuildContext context) {
    final busy = _isPicking || _runningInference;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _SourceTile(
                icon: Icons.flight_takeoff,
                label: 'Live UAV Stream',
                subtitle: 'DJI MSDKv5',
                primary: true,
                onTap: _runningInference ? null : _openUavStream,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SourceTile(
                icon: Icons.camera_alt_outlined,
                label: 'Live Camera Feed',
                subtitle: 'Local test',
                onTap: _runningInference ? null : _openCamera,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _SourceTile(
                icon: Icons.photo_library_outlined,
                label: 'Upload from Gallery',
                subtitle: 'Single image',
                loading: _isPicking && !_pickingVideo,
                onTap: busy ? null : _pickFromGallery,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SourceTile(
                icon: Icons.video_library_outlined,
                label: 'Detect in Video',
                subtitle: 'Recorded clip',
                loading: _pickingVideo,
                onTap: busy ? null : _pickVideo,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPreview(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final image = _selectedImage;
    final result = _imageResult;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: image == null ? AppTheme.surfaceLight : const Color(0xFF101512),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (image == null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceSubtle,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.image_outlined,
                        size: 28,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'No image selected',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Upload a rubber leaf photo or capture one from the camera.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Image.file(
              File(image.path),
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) => Center(
                child: Text(
                  'Could not load the selected image',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.8)),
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
            Positioned(top: 10, left: 10, right: 10, child: _buildImageStatus()),
        ],
      ),
    );
  }

  Widget _buildImageStatus() {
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
      color = Colors.amberAccent;
    } else if (_model == null) {
      text = 'Select a model to run detection on this image.';
      icon = Icons.info_outline;
      color = Colors.white;
    } else {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppTheme.hudSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.hudBorder),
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

class _SourceTile extends StatelessWidget {
  const _SourceTile({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onTap,
    this.primary = false,
    this.loading = false,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback? onTap;
  final bool primary;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null;
    final bg = primary ? AppTheme.forestPrimary : AppTheme.surfaceLight;
    final border = primary ? AppTheme.forestPrimary : AppTheme.borderLight;
    final fg = primary ? Colors.white : AppTheme.inkPrimary;
    final muted = primary
        ? Colors.white.withValues(alpha: 0.78)
        : AppTheme.inkMuted;

    return Material(
      color: disabled ? bg.withValues(alpha: 0.65) : bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: primary
                      ? Colors.white.withValues(alpha: 0.16)
                      : AppTheme.surfaceSubtle,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: loading
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: fg,
                          ),
                        )
                      : Icon(
                          icon,
                          size: 19,
                          color: primary ? Colors.white : AppTheme.forestPrimary,
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: fg,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
