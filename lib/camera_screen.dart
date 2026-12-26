import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_litert/flutter_litert.dart';

import 'models/model_config.dart';
import 'services/detection_decoder.dart';
import 'services/detection_isolate.dart';
import 'theme/app_theme.dart';
import 'widgets/detection_overlay.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key, this.model, required this.settings});

  final ModelConfig? model;
  final DetectorSettings settings;

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  CameraController? _controller;
  Future<void>? _initializeControllerFuture;
  CameraDescription? _camera;
  DetectionIsolate? _detector;
  DetectionResult? _result;
  final FrameThrottle _throttle = FrameThrottle();
  final FpsCounter _fpsCounter = FpsCounter();
  String? _errorMessage;
  String? _detectorError;
  bool _isCapturing = false;
  bool _isCameraActive = false;
  bool _isStreaming = false;
  bool _startingDetector = false;
  int _fps = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _throttle.reset();
    unawaited(_detector?.dispose());
    _detector = null;
    unawaited(_controller?.dispose());
    _controller = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      unawaited(_disposeController());
    } else if (state == AppLifecycleState.resumed && !_isCameraActive) {
      unawaited(_initializeCamera());
    }
  }

  Future<void> _initializeCamera() async {
    if (_isCameraActive) return;
    _isCameraActive = true;

    try {
      final cameras = await availableCameras();
      if (!mounted) return;
      if (cameras.isEmpty) {
        throw CameraException(
          'noCamera',
          'No cameras are available on this device.',
        );
      }

      final camera = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        camera,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );

      _camera = camera;
      _controller = controller;
      final initializeFuture = controller.initialize();
      _initializeControllerFuture = initializeFuture;
      await initializeFuture;

      if (!mounted || _controller != controller) return;
      setState(() {
        _errorMessage = null;
      });

      if (widget.model != null) {
        await _startDetector();
        if (!mounted || _controller != controller) return;
        await _startStream(controller);
      }
    } on CameraException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = _describeCameraError(error);
        _isCameraActive = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Could not start the camera: $error';
        _isCameraActive = false;
      });
    }
  }

  Future<void> _startDetector() async {
    final model = widget.model;
    if (model == null || _detector != null || _startingDetector) return;
    setState(() => _startingDetector = true);
    try {
      final config = effectiveModelConfig(model, widget.settings);
      final detector = await DetectionIsolate.start(
        config: config,
        settings: widget.settings,
      );
      if (!mounted) {
        unawaited(detector.dispose());
        return;
      }
      setState(() {
        _detector = detector;
        _startingDetector = false;
        _detectorError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _startingDetector = false;
        _detectorError = 'Could not start detection: $error';
      });
    }
  }

  Future<void> _startStream(CameraController controller) async {
    if (controller.value.isStreamingImages || !mounted) return;
    try {
      await controller.startImageStream(_onCameraImage);
      if (!mounted) return;
      setState(() => _isStreaming = true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _detectorError = 'Could not start live detection: $error');
    }
  }

  void _onCameraImage(CameraImage image) {
    if (_throttle.isBusy) return;
    unawaited(
      _throttle.run(() async {
        final controller = _controller;
        final camera = _camera;
        final detector = _detector;
        if (controller == null || camera == null || detector == null) return;

        try {
          final rotation = rotationForFrame(
            width: image.width,
            height: image.height,
            sensorOrientation: camera.sensorOrientation,
            isFrontCamera: camera.lensDirection == CameraLensDirection.front,
            deviceOrientation: controller.value.deviceOrientation,
          );
          final frame = prepareCameraFrameFromImage(image, rotation: rotation);
          if (frame == null) return;
          final result = await detector.detect(frame);
          if (!mounted) return;
          final refreshed = _fpsCounter.tick();
          if (result != null) {
            setState(() {
              _result = result;
              if (refreshed) _fps = _fpsCounter.fps;
            });
          } else if (refreshed) {
            setState(() => _fps = _fpsCounter.fps);
          }
        } catch (error) {
          if (!mounted) return;
          setState(() {
            _detectorError = 'Live detection failed: $error';
          });
        }
      }),
    );
  }

  Future<void> _disposeController() async {
    final controller = _controller;
    _controller = null;
    _initializeControllerFuture = null;
    _camera = null;
    _isCameraActive = false;
    _isStreaming = false;
    _throttle.reset();
    if (controller != null) {
      if (controller.value.isStreamingImages) {
        try {
          await controller.stopImageStream();
        } catch (_) {
          // The controller may already be shutting down.
        }
      }
      await controller.dispose();
    }
    if (!mounted) return;
    setState(() {
      _result = null;
      _fps = 0;
      _fpsCounter.reset();
    });
  }

  Future<void> _takePicture() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _isCapturing) {
      return;
    }

    setState(() => _isCapturing = true);
    try {
      if (controller.value.isStreamingImages) {
        await controller.stopImageStream();
        if (mounted) setState(() => _isStreaming = false);
      }
      _throttle.reset();
      final photo = await controller.takePicture();
      if (!mounted) return;
      Navigator.of(context).pop(photo);
    } on CameraException catch (error) {
      if (!mounted) return;
      setState(() => _isCapturing = false);
      _showError(_describeCameraError(error));
    } catch (error) {
      if (!mounted) return;
      setState(() => _isCapturing = false);
      _showError('Could not take a picture: $error');
    }
  }

  String _describeCameraError(CameraException error) {
    switch (error.code) {
      case 'CameraAccessDenied':
      case 'CameraAccessDeniedWithoutPrompt':
        return 'Camera access was denied. Enable the camera permission in '
            'Settings and try again.';
      case 'CameraAccessRestricted':
        return 'Camera access is restricted on this device.';
      case 'cameraPermission':
        return 'Camera permission is required to show the live feed.';
      case 'noCamera':
        return error.description ?? 'No cameras are available on this device.';
      default:
        return error.description ?? 'Camera error: ${error.code}';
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
      backgroundColor: const Color(0xFF0E1410),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0E1410),
        foregroundColor: Colors.white,
        title: const Text(
          'Live Camera Feed',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.hudSurface,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppTheme.hudBorder),
                ),
                child: Text(
                  widget.settings.accelerator.label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.no_photography_outlined,
                size: 52,
                color: Colors.white70,
              ),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _initializeCamera,
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }

    final controller = _controller;
    final initializeFuture = _initializeControllerFuture;
    if (controller == null || initializeFuture == null) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }

    return FutureBuilder<void>(
      future: initializeFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting ||
            !controller.value.isInitialized) {
          return const Center(
            child: CircularProgressIndicator(color: Colors.white),
          );
        }

        return Stack(
          fit: StackFit.expand,
          children: [
            _buildPreview(controller),
            Positioned.fill(
              child: DetectionOverlay(
                detections: _result?.detections ?? const [],
                sourceWidth: _result?.sourceWidth ?? 0,
                sourceHeight: _result?.sourceHeight ?? 0,
                labels: widget.model?.labels ?? const [],
                mirror: _camera?.lensDirection == CameraLensDirection.front,
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: _buildStatus(),
                ),
              ),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if ((_result?.detections.length ?? 0) > 0) ...[
                        _buildLiveClassStrip(),
                        const SizedBox(height: 12),
                      ],
                      FloatingActionButton.large(
                        backgroundColor: Colors.white,
                        foregroundColor: AppTheme.forestPrimary,
                        onPressed: _isCapturing ? null : _takePicture,
                        tooltip: 'Take picture',
                        child: _isCapturing
                            ? const SizedBox(
                                width: 28,
                                height: 28,
                                child: CircularProgressIndicator(
                                  strokeWidth: 3,
                                ),
                              )
                            : const Icon(Icons.camera_alt),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildLiveClassStrip() {
    final result = _result;
    if (result == null || result.detections.isEmpty) {
      return const SizedBox.shrink();
    }
    final tally = <int, int>{};
    for (final d in result.detections) {
      tally[d.cls] = (tally[d.cls] ?? 0) + 1;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.hudSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.hudBorder),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        alignment: WrapAlignment.center,
        children: [
          for (final entry in tally.entries)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: AppTheme.colorForClass(
                      entry.key,
                      widget.model?.labelFor(entry.key) ?? '${entry.key}',
                    ),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  '${widget.model?.labelFor(entry.key) ?? entry.key}: ${entry.value}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: kTabularFigures,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildPreview(CameraController controller) {
    final aspect = controller.value.aspectRatio;
    final portrait = MediaQuery.orientationOf(context) == Orientation.portrait;
    final previewAspect = portrait ? 1 / aspect : aspect;
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: 1000 * previewAspect,
          height: 1000,
          child: CameraPreview(controller),
        ),
      ),
    );
  }

  Widget _buildStatus() {
    final model = widget.model;
    final result = _result;
    final inferenceMs = result == null
        ? '—'
        : '${(result.inferenceMicros / 1000).toStringAsFixed(1)} ms';

    final String text;
    if (model == null) {
      text = 'Load a model to enable detection';
    } else if (_startingDetector) {
      text = 'Loading ${model.displayName}...';
    } else if (_detectorError != null) {
      text = _detectorError!;
    } else if (!_isStreaming) {
      text = 'Starting live detection...';
    } else {
      text =
          '${model.displayName}  ·  $_fps FPS  ·  $inferenceMs  ·  '
          '${result?.detections.length ?? 0} objects';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.hudSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.hudBorder),
      ),
      child: Row(
        children: [
          Icon(
            _detectorError == null ? Icons.radar : Icons.error_outline,
            color: _detectorError == null
                ? const Color(0xFF7CD99E)
                : Colors.amberAccent,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontFeatures: kTabularFigures,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
