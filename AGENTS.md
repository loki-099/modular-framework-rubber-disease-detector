# AGENTS.md

Guidance for AI coding agents working in this repository (`litert_test` — Modular Framework for Rubber Tree Disease Detection).

## Project Overview

This is a Flutter object-detection application powered by **Google LiteRT** (`flutter_litert`). It lets users dynamically import `.tflite` / `.lite` / `.bin` YOLO models at runtime, inspect model tensors and embedded metadata, and run on-device inference across three input sources:

1. **Single image** (gallery or captured photo) on `HomeScreen` ([`lib/main.dart`](lib/main.dart))
2. **Live camera stream** on `CameraScreen` ([`lib/camera_screen.dart`](lib/camera_screen.dart))
3. **Local video files** (sampled frames + synced playback overlay) on `VideoInferenceScreen` ([`lib/video_inference_screen.dart`](lib/video_inference_screen.dart))

Currently, only the **Android** platform host exists (`android/`, JVM 17, Gradle Kotlin DSL, `CAMERA` permission).

## Key Commands

```bash
# Install dependencies
flutter pub get

# Static analysis (flutter_lints; excludes build/** and android/**)
flutter analyze

# Run all unit and widget tests
flutter test

# Run a single test file
flutter test test/detection_decoder_test.dart

# Run on a connected Android device (recommended for camera, delegates, and snapframes)
flutter run
```

Always run `flutter analyze` and `flutter test` after making changes to Dart code.

## Repository Structure

```text
lib/
├── main.dart                         # App entry point and HomeScreen (image preview, nav hub)
├── camera_screen.dart                # Live YUV420 camera stream + DetectionIsolate + photo capture
├── video_inference_screen.dart       # Batch video frame extraction + timeline playback overlay
├── model_library_screen.dart         # Runtime model import, activation, label pairing, deletion
├── models/
│   └── model_config.dart             # ModelConfig, DetectorSettings, enums, effectiveModelConfig()
├── services/
│   ├── detection_isolate.dart        # Background Isolate wrapper & LiteRT Interpreter lifecycle
│   ├── detection_decoder.dart        # YOLO raw & end-to-end decoding, auto-sigmoid/norm, class-wise NMS
│   ├── yuv_preprocessor.dart         # YUV420 (NV12/NV21/I420) & RGBA/BGRA -> RGB + rotation + letterbox
│   ├── image_frame.dart              # Decodes image files/bytes to RGBA CameraFrame via dart:ui
│   ├── model_inspector.dart          # Inspects tensor shapes/types via LiteRT + ModelMetadata
│   ├── model_metadata.dart           # Parses Ultralytics/TFLite zip or appended JSON metadata
│   ├── model_repository.dart         # File storage under app support + SharedPreferences persistence
│   ├── video_frame_extractor.dart    # VideoFrameExtractor interface & Snapframes implementation
│   └── video_detection_timeline.dart # Timestamp sampling & binary-search timeline lookup
└── widgets/
    ├── detection_overlay.dart        # CustomPainter bounding boxes + labels (cover/contain + mirror)
    ├── model_card.dart               # Active model summary card on HomeScreen
    └── settings_dialog.dart          # DetectorSettings modal dialog

test/                                 # Unit & widget tests mirroring lib/
docs/                                 # Project technical documentation (see docs/README.md)
```

For a deeper breakdown of the inference pipeline, isolate message protocol, tensor decoding, and storage schema, see [`docs/architecture.md`](docs/architecture.md).

## Architecture & Critical Invariants

- **Isolate-driven inference**: All preprocessing (`YuvPreprocessor`), LiteRT `Interpreter.invoke()`, and post-processing (`DetectionDecoder`) run inside `DetectionIsolate` (`lib/services/detection_isolate.dart`), never on the UI thread.
- **Native resource cleanup**: Always release LiteRT native handles (`interpreter.close()`, `delegate?.delete()`, `options.delete()`) and `dart:ui` resources (`image.dispose()`, `codec.dispose()`) in `dispose()` / `finally` blocks.
- **Single-active detector ownership**: `HomeScreen` calls `_resetDetector()` before navigating to `CameraScreen`, `VideoInferenceScreen`, or `ModelLibraryScreen`, and when `DetectorSettings` change. Each screen owns and disposes its own `DetectionIsolate`.
- **Frame backpressure**: `DetectionIsolate.detect()` drops incoming frames (returning `null`) while `_busy` is `true`; `CameraScreen` also gates frames with `FrameThrottle`. Do not queue unbounded frames into the worker isolate.
- **Isolate serialization compatibility**: `ModelConfig` and `DetectorSettings` cross the isolate boundary via `toJson()` / `fromJson()` and are persisted in `SharedPreferences`. When adding or modifying fields, update constructors, `copyWith()`, `toJson()`, `fromJson()`, and safe fallback defaults (especially enum lookup via `_enumByName`).
- **Accelerator fallback**: `DetectorAccelerator.gpu` automatically falls back to `DetectorAccelerator.xnnpack` if `!interpreter.hasActiveDelegate`. All modes currently run with `numThreads: 2`.
- **Quantized tensor I/O**: `_setInput()` and `_tensorToFloat32()` in `detection_isolate.dart` support `float32`, `int8`, `uint8`, and `int16` tensors using `tensor.params.scale` and `zeroPoint`. Preserve quantization math when touching tensor I/O.
- **Coordinate space & BoxFit parity**: `DetectionDecoder` outputs `bboxXYXY` in source image pixel coordinates (`sourceWidth` × `sourceHeight`) after undoing `LetterboxParams`. `DetectionOverlay` must match the underlying preview's `BoxFit` and mirroring:
  - `CameraScreen`: `BoxFit.cover`, `mirror: true` only for front camera
  - `HomeScreen` image preview & `VideoInferenceScreen`: `BoxFit.contain`, `mirror: false`
- **Model repository layout**: `ModelRepository` copies imported models to `<ApplicationSupport>/models/<sanitized>_<timestamp>/model.tflite` (plus optional `labels.txt`) using a `.tmp` staging file that is cleaned up if `ModelInspector.inspect()` fails. `loadLibrary()` prunes missing files and migrates the legacy `detector.model` preference key to `detector.models` + `detector.activeModel`.

## Coding Conventions

- **State management**: Keep using vanilla Flutter `StatefulWidget` / `StatelessWidget` and `ValueListenableBuilder`. Do not introduce heavy state-management frameworks without explicit user approval.
- **Async safety**: Always guard `setState`, `ScaffoldMessenger`, and `Navigator` calls after `await` with `if (!mounted) return;`. Use `unawaited(...)` for fire-and-forget async disposal or triggers.
- **Lifecycle**: Screens holding hardware or media controllers (`CameraScreen`, `VideoInferenceScreen`) implement `WidgetsBindingObserver` to release/pause resources when backgrounded.
- **Linting**: Follow `analysis_options.yaml` (`package:flutter_lints/flutter.yaml`). Avoid adding `// ignore:` comments unless strictly justified.
- **Pure logic for ML math**: Keep preprocessing, decoding, metadata parsing, and timeline logic pure Dart (free of widget or platform channel coupling) so it stays fast and deterministic under `flutter test`.

## Testing Guidelines

- Native LiteRT runtime calls require platform binaries and are not invoked directly in standard host widget/unit tests. Keep tests isolated from native bindings by:
  - Passing `ModelRepository(modelRoot: tempDir)` and calling `SharedPreferences.setMockInitialValues({})`
  - Injecting a fake `VideoFrameExtractor` into `VideoInferenceScreen` when testing video workflows
  - Testing `YuvPreprocessor`, `DetectionDecoder`, `ModelMetadata`, `VideoDetectionTimeline`, and `DetectorSettings` directly with synthetic `Float32List` / `Uint8List` buffers
- For widget tests simulating narrow phone screens, follow the pattern in `test/widget_test.dart` (set `tester.view.physicalSize` and `devicePixelRatio` with `addTearDown` resets, and use `tester.ensureVisible(...)` before tapping controls inside scrollable views).

## Documentation

Keep [`docs/`](docs/README.md) and this `AGENTS.md` up to date when adding new screens, model formats, inference pipelines, or platform targets.
