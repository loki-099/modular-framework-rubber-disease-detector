import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import 'models/model_config.dart';
import 'services/detection_isolate.dart';
import 'services/image_frame.dart';
import 'services/video_detection_timeline.dart';
import 'services/video_frame_extractor.dart';
import 'widgets/detection_overlay.dart';

class VideoInferenceScreen extends StatefulWidget {
  const VideoInferenceScreen({
    super.key,
    required this.video,
    required this.model,
    required this.settings,
    this.extractor,
  });

  final XFile video;
  final ModelConfig model;
  final DetectorSettings settings;
  final VideoFrameExtractor? extractor;

  @override
  State<VideoInferenceScreen> createState() => _VideoInferenceScreenState();
}

class _VideoInferenceScreenState extends State<VideoInferenceScreen>
    with WidgetsBindingObserver {
  late final VideoFrameExtractor _extractor;
  VideoPlayerController? _controller;
  DetectionIsolate? _detector;
  VideoDetectionTimeline _timeline = VideoDetectionTimeline(
    const <VideoDetectionFrame>[],
  );
  String? _error;
  bool _initializing = true;
  bool _processing = false;
  bool _processingComplete = false;
  bool _cancelled = false;
  int _processed = 0;
  int _total = 0;

  @override
  void initState() {
    super.initState();
    _extractor = widget.extractor ?? const SnapframesVideoFrameExtractor();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_start());
  }

  @override
  void dispose() {
    _cancelled = true;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_detector?.dispose());
    _detector = null;
    unawaited(_controller?.dispose());
    _controller = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(_controller?.pause());
    }
  }

  VideoPlayerController _createController(String path) {
    final uri = Uri.tryParse(path);
    if (uri != null && uri.scheme == 'content') {
      return VideoPlayerController.contentUri(uri);
    }
    return VideoPlayerController.file(File(path));
  }

  Future<void> _start() async {
    try {
      final controller = _createController(widget.video.path);
      _controller = controller;
      await controller.initialize();
      if (!mounted || _cancelled) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(true);
      if (!mounted || _cancelled) return;
      setState(() => _initializing = false);
      await _runInference(controller);
    } catch (error) {
      if (!mounted || _cancelled) return;
      setState(() {
        _initializing = false;
        _processing = false;
        _error = 'Could not open the video: $error';
      });
    }
  }

  Future<void> _runInference(VideoPlayerController controller) async {
    try {
      final activeDetector = await DetectionIsolate.start(
        config: effectiveModelConfig(widget.model, widget.settings),
        settings: widget.settings,
      );
      if (!mounted || _cancelled) {
        await activeDetector.dispose();
        return;
      }
      _detector = activeDetector;

      var duration = controller.value.duration;
      if (duration <= Duration.zero) {
        duration = await _extractor.duration(widget.video.path);
      }
      final timestamps = sampleVideoTimestamps(duration);
      if (timestamps.isEmpty) {
        throw StateError('This video is too short to analyze.');
      }

      setState(() {
        _processing = true;
        _processingComplete = false;
        _processed = 0;
        _total = timestamps.length;
        _error = null;
      });

      final frames = <VideoDetectionFrame>[];
      var failedFrames = 0;
      const batchSize = 8;

      for (var start = 0; start < timestamps.length; start += batchSize) {
        if (!mounted || _cancelled) return;
        final end = math.min(start + batchSize, timestamps.length);
        final batch = timestamps.sublist(start, end);
        final bytes = await _extractor.framesAt(widget.video.path, batch);

        for (var index = 0; index < batch.length; index++) {
          if (!mounted || _cancelled) return;
          final data = bytes[index];
          if (data == null) {
            failedFrames++;
          } else {
            try {
              final frame = await cameraFrameFromImageBytes(data);
              final result = await activeDetector.detect(frame);
              if (result == null) {
                failedFrames++;
              } else {
                frames.add(
                  VideoDetectionFrame(timestamp: batch[index], result: result),
                );
              }
            } catch (_) {
              failedFrames++;
            }
          }
          _processed++;
          if (mounted) setState(() {});
        }
      }

      if (!mounted || _cancelled) return;
      if (frames.isEmpty && failedFrames == timestamps.length) {
        throw StateError('No video frames could be analyzed.');
      }

      _timeline = VideoDetectionTimeline(frames);
      setState(() {
        _processing = false;
        _processingComplete = true;
      });
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        await controller.play();
      }
    } catch (error) {
      if (!mounted || _cancelled) return;
      setState(() {
        _processing = false;
        _error = 'Could not analyze the video: $error';
      });
    } finally {
      final activeDetector = _detector;
      _detector = null;
      await activeDetector?.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final ready = controller != null && controller.value.isInitialized;

    return Scaffold(
      appBar: AppBar(title: const Text('Video Detection')),
      body: SafeArea(
        child: _initializing
            ? _buildLoading()
            : !ready
            ? _buildOpenError()
            : _buildContent(controller),
      ),
    );
  }

  Widget _buildLoading() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('Preparing video...'),
        ],
      ),
    );
  }

  Widget _buildOpenError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          _error ?? 'Could not open the video.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  Widget _buildContent(VideoPlayerController controller) {
    return Column(
      children: [
        Expanded(child: _buildVideo(controller)),
        if (_error != null) _buildErrorBanner(),
        if (_processing) _buildProgress(),
        _buildControls(controller),
      ],
    );
  }

  Widget _buildVideo(VideoPlayerController controller) {
    final aspectRatio = controller.value.aspectRatio;
    final ratio = aspectRatio.isFinite && aspectRatio > 0
        ? aspectRatio
        : 16 / 9;

    return Container(
      color: Colors.black,
      child: Center(
        child: AspectRatio(
          aspectRatio: ratio,
          child: Stack(
            fit: StackFit.expand,
            children: [
              VideoPlayer(controller),
              ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: controller,
                builder: (context, value, child) {
                  final result = _timeline.resultAt(value.position);
                  return DetectionOverlay(
                    detections: result?.detections ?? const [],
                    sourceWidth: result?.sourceWidth ?? 0,
                    sourceHeight: result?.sourceHeight ?? 0,
                    labels: widget.model.labels,
                    mirror: false,
                    fit: BoxFit.contain,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorBanner() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.orange),
          const SizedBox(width: 8),
          Expanded(child: Text(_error!)),
        ],
      ),
    );
  }

  Widget _buildProgress() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LinearProgressIndicator(
            value: _total == 0 ? null : _processed / _total,
          ),
          const SizedBox(height: 8),
          Text(
            'Analyzing frames $_processed / $_total',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildControls(VideoPlayerController controller) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          ValueListenableBuilder<VideoPlayerValue>(
            valueListenable: controller,
            builder: (context, value, child) {
              final playing = value.isPlaying;
              final canControl =
                  !_processing && _processingComplete && _error == null;
              return IconButton.filled(
                onPressed: canControl
                    ? () {
                        if (playing) {
                          unawaited(controller.pause());
                        } else {
                          unawaited(controller.play());
                        }
                      }
                    : null,
                icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                tooltip: playing ? 'Pause' : 'Play',
              );
            },
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _statusText(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (_processingComplete) const Icon(Icons.loop, size: 20),
        ],
      ),
    );
  }

  String _statusText() {
    if (_processing) return 'Analyzing frames $_processed / $_total';
    if (_error != null) return 'Analysis failed';
    if (_processingComplete) {
      return '${_timeline.frames.length} frames analyzed | Looping';
    }
    return 'Preparing video...';
  }
}
