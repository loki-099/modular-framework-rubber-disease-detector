# Architecture & Inference Pipeline

This document describes the runtime architecture, inference data flow, model formats, and persistence layout of `litert_test`.

## High-Level Data Flow

```text
Live Camera (YUV420) ──► prepareCameraFrameFromImage ──┐
Gallery / Photo      ──► cameraFrameFromImageFile    ──┼──► DetectionIsolate
Video (snapframes)   ──► cameraFrameFromImageBytes   ──┘         │
                                                                 ▼
                                                     YuvPreprocessor.preprocess()
                                                     (color convert, rotate, letterbox, normalize)
                                                                 │
                                                                 ▼
                                                     LiteRT Interpreter.invoke()
                                                     (CPU / XNNPACK / GPU delegate, quantization I/O)
                                                                 │
                                                                 ▼
                                                     DetectionDecoder.decode()
                                                     (YOLO raw / end-to-end, un-letterbox, class NMS)
                                                                 │
                                                                 ▼
                                                     DetectionResult -> DetectionOverlay
```

## Screens & Detector Ownership

| Screen | File | Input Source | Overlay Fit | Detector Lifecycle |
| :--- | :--- | :--- | :--- | :--- |
| `HomeScreen` | `lib/main.dart` | Gallery image / captured photo | `BoxFit.contain` | Lazy-started for single-image inference; reset before navigating to other screens or changing settings. |
| `CameraScreen` | `lib/camera_screen.dart` | `CameraController` (`ImageFormatGroup.yuv420`, `ResolutionPreset.medium`) | `BoxFit.cover` (`mirror` on front camera) | Starts on camera init when a model is active; gated by `FrameThrottle`; disposed on screen exit. |
| `VideoInferenceScreen` | `lib/video_inference_screen.dart` | `SnapframesVideoFrameExtractor` (batches of 8 frames, up to 4 FPS / 300 frames max) | `BoxFit.contain` | Started for batch analysis, disposed immediately in `finally` once `VideoDetectionTimeline` is built. |
| `ModelLibraryScreen` | `lib/model_library_screen.dart` | `FilePicker` (`.tflite`, `.lite`, `.bin`, `.txt`, `.labels`) | N/A | Uses `ModelInspector` briefly on import and immediately closes the interpreter. |

## Background Isolate Protocol (`DetectionIsolate`)

`DetectionIsolate` (`lib/services/detection_isolate.dart`) spawns a dedicated worker isolate (`debugName: 'yolo-detector'`) and communicates via typed map messages:

1. **Handshake**: Worker sends its `SendPort` → main thread sends `{'type': 'init', 'config': ..., 'settings': ...}` → worker initializes the LiteRT `Interpreter` and replies `{'type': 'ready'}` (30s startup timeout).
2. **Inference**: Main thread sends `{'type': 'frame', 'id': int, 'bytes': TransferableTypedData, 'width', 'height', 'strideCols', 'conversion', 'rotation'}` → worker replies `{'type': 'result', 'id', 'detections', 'sourceWidth', 'sourceHeight', 'inferenceMicros', 'preprocessMicros', 'decodeMicros'}` or `{'type': 'error', 'id', 'message'}`.
   - Only one frame may be in flight at a time (`_busy` guard); additional calls to `detect()` return `null`.
3. **Teardown**: Main thread sends `{'type': 'dispose'}` → worker closes `Interpreter`, deletes `Delegate` and `InterpreterOptions`, and replies `{'type': 'disposed'}` (2s timeout before `Isolate.kill`).

### Delegate & Quantization Handling

- **Accelerators**: `DetectorAccelerator.cpu` (`PerformanceMode.disabled`), `xnnpack` (`PerformanceMode.xnnpack`, default), and `gpu` (`PerformanceMode.gpu`), each with `numThreads: 2`. If `gpu` loads without an active delegate (`!interpreter.hasActiveDelegate`), the worker cleanly closes it and falls back to `xnnpack`.
- **Tensor types**: Supports `float32`, `int8`, `uint8`, and `int16` on both input and output tensors via `tensor.params.scale` and `tensor.params.zeroPoint`.

## Preprocessing (`YuvPreprocessor`)

`YuvPreprocessor.preprocess()` (`lib/services/yuv_preprocessor.dart`):

1. Converts input frames (`yuv2bgrNv12`, `yuv2bgrNv21`, `yuv2bgrI420`, `rgba2bgr`, `bgra2bgr`) into tightly packed RGB bytes while applying optional clockwise rotation (`cw90`, `cw180`, `cw270`).
2. Computes `LetterboxParams` and bilinearly resizes into `inputWidth × inputHeight` padded with RGB value `114` (normalized).
3. Normalizes pixel values according to `NormalizationPreset`:
   - `zeroToOne`: `v / 255`
   - `minusOneToOne`: `(v / 255) * 2 - 1`
   - `imagenet`: `(v / 255 - mean) / std` with RGB means `[0.485, 0.456, 0.406]` and stds `[0.229, 0.224, 0.225]`
4. Writes output in either `NHWC` or `NCHW` layout matching `ModelConfig.inputLayout`.

## Model Inspection & Tensor Decoding

### `ModelMetadata` & `ModelInspector`

- `ModelMetadata.fromBytes()` (`lib/services/model_metadata.dart`) extracts embedded Ultralytics/TFLite metadata first from a ZIP archive entry ending in `metadata.json`, or falls back to scanning appended JSON objects containing `"task"`, `"names"`, or `"imgsz"`.
- `ModelInspector.inspect()` (`lib/services/model_inspector.dart`) opens the model with a temporary CPU `Interpreter` to infer:
  - 4D input layout (`NHWC` vs `NCHW`) and `inputWidth` / `inputHeight`
  - 3D output head: `yoloEndToEnd` when one of the two trailing dimensions is `6` and the other is `<= 1000`; otherwise `yoloRaw`
  - `channelMajor` orientation and `hasObjectness` (`channels == labels.length + 5` for raw heads)

### `DetectionDecoder`

`DetectionDecoder.decode()` (`lib/services/detection_decoder.dart`):

- **`yoloRaw`**: Reads `[cx, cy, w, h, (obj?), class_0..class_N]`. Auto-detects normalized vs pixel box coordinates (checks first 100 anchors for max coordinate `<= 2.0`) and auto-detects logits vs probabilities when `ScoreActivation.auto` is selected (applies sigmoid if any score exceeds `1.0001`).
- **`yoloEndToEnd`**: Reads `[x1, y1, x2, y2, score, classId]`.
- Un-letterboxes coordinates back to source image space, clamps to `[0, sourceWidth] × [0, sourceHeight]`, caps candidates at the top 3,000 by score, and runs per-class IoU NMS up to `settings.maxDetections`.

## Local Persistence (`ModelRepository`)

- **Model files**: Stored under `<ApplicationSupportDirectory>/models/<sanitizedName>_<microseconds>/`:
  - `model.tflite` (staged via `model.tflite.tmp` and verified before rename)
  - `labels.txt` (optional, copied when paired by the user)
- **`SharedPreferences` keys**:
  - `detector.models` — JSON array of `ModelConfig`
  - `detector.activeModel` — `modelPath` string of the active model
  - `detector.settings` — JSON object of `DetectorSettings`
  - `detector.model` — Legacy single-model key (automatically migrated on `loadLibrary()`)
