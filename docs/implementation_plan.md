# Implementation Plan: Modular YOLO-Based Android Object Detection Framework

**Research Project:** *A Modular Mobile-Based Object Detection Framework Using YOLO Models for UAV-Assisted Rubber Leaf Disease Monitoring*  
**Platform & Stack:** Android only · Flutter & Dart · `flutter_litert` (Google LiteRT) · DJI Mobile SDK v5 (MSDKv5)

---

## 1. Executive Summary & Architectural Decisions

This plan refactors the existing `litert_test` codebase in-place into a clean **9-component modular architecture** with a **single shared inference pipeline** used across all input sources, while preserving and expanding the existing unit and widget test suite.

### Key Agreed Design Decisions

| Topic | Decision |
| :--- | :--- |
| **Evolution Strategy** | Refactor existing `lib/` in-place into the 9-component modular architecture; keep and extend existing tests. |
| **Live UAV Stream** | Integrate **DJI Mobile SDK v5 (MSDKv5)** via a native Android Kotlin bridge (`CameraStreamManager` → Flutter `SurfaceTexture` + backpressure-gated YUV/RGBA frame listener), while keeping the phone's built-in camera as an offline/indoor local test source. |
| **DJI App Key Security** | Never commit the DJI App Key into source files or docs. Store it in gitignored `android/local.properties` (`DJI_API_KEY=...`) and inject into `AndroidManifest.xml` via Gradle `manifestPlaceholders`. |
| **Model Validation** | Validate 4D image input & 3D detection output compatibility on import. **Warn** (do not hard-block) on non-FP32/quantized models, displaying a clear FP32/quantized status badge. Allow **any class count** via embedded metadata or `labels.txt` so the framework stays model-agnostic while targeting the 4 rubber-leaf classes. |
| **Model Adapter Gate** | Enforce an explicit **Model Inspection Gate** before finalizing `YOLOv8n`, `YOLO11n`, and `YOLO26n` adapters. Do not assume or invent tensor shapes, layouts, or NMS requirements prior to inspecting actual exported `.tflite` files. |
| **Recorded Video Mode** | Retain batch extraction + synced `VideoDetectionTimeline` playback via `snapframes`, upgraded with **Play / Pause / Stop** controls, seek bar, live processing FPS, shared `InferenceController`, and `ResultsPanel`. |
| **Settings UX** | Expose the 4 core controls prominently (**Confidence**, **NMS IoU**, **Max Detections**, **Inference Backend**) and place normalization / output-head / score-activation overrides under an expandable **Advanced** section (defaulting to `0.0–1.0` normalization and auto-detection). |
| **Performance & Research Metrics** | Display live latency, FPS, active backend (including GPU→XNNPACK fallback), and Android RAM usage (PSS + native heap + Dart RSS) in the Results Panel, plus **CSV / JSON benchmark export** for thesis evaluation. |

### Target Detection Classes (Rubber Leaf Research Scope)

1. **Powdery mildew**
2. **Colletotrichum leaf disease** (anthracnose)
3. **Pestalotiopsis leaf spot or fall disease**
4. **Healthy rubber leaves**

*(Detection unit: individual rubber leaflet; no temporal tracking across frames; framework remains reusable for any compatible YOLO `.tflite` model and custom `labels.txt`.)*

---

## 2. Target 9-Component Modular Architecture

### Component Responsibilities & Mapping from Existing Code

| # | Component | Target Location | Responsibility | Refactored From |
| :- | :--- | :--- | :--- | :--- |
| 1 | **`ModelManager`** | `lib/core/models/model_manager.dart` + `model_config.dart`, `model_inspector.dart`, `model_metadata.dart` | Import `.tflite` and `labels.txt`, inspect tensors/metadata, validate compatibility (warn on non-FP32), persist local model library, activate/switch/delete models, notify `InferenceController`. | `model_repository.dart`, `model_inspector.dart`, `model_metadata.dart`, `model_config.dart` |
| 2 | **`ModelAdapter`** | `lib/core/adapters/model_adapter.dart` + `yolov8_adapter.dart`, `yolo11_adapter.dart`, `yolo26_adapter.dart`, `generic_yolo_adapter.dart`, `model_adapter_registry.dart` | Interpret model-specific input/output tensor descriptors, coordinate scaling, score activation, and NMS requirements for YOLOv8n, YOLO11n, YOLO26n, and generic YOLO models without changing `InferenceEngine`. | Extracted from `detection_decoder.dart` & `model_inspector.dart` |
| 3 | **`Preprocessor`** | `lib/core/pipeline/preprocessor.dart` | Convert YUV420 (NV12/NV21/I420) & RGBA/BGRA frames to RGB, rotate, letterbox-resize to model input dimensions, normalize to `0.0–1.0` (or advanced preset), pack into `NHWC`/`NCHW`. | `yuv_preprocessor.dart` |
| 4 | **`InferenceEngine`** | `lib/core/pipeline/inference_engine.dart` | Long-lived background Dart `Isolate` owning the single LiteRT `Interpreter`, `Delegate` (XNNPACK default, GPU with automatic XNNPACK/CPU fallback, CPU), and `InterpreterOptions`. Reports actual active backend & native timings. | `detection_isolate.dart` |
| 5 | **`Postprocessor`** | `lib/core/pipeline/postprocessor.dart` | Invoke active `ModelAdapter` to decode raw outputs, apply confidence filtering, run class-wise NMS only when required by the adapter, and un-letterbox coordinates into source image pixel space. | `detection_decoder.dart` |
| 6 | **`DetectionRenderer`** | `lib/ui/widgets/detection_renderer.dart` | `CustomPainter` overlay drawing bounding boxes, class labels, and confidence percentages with `BoxFit.contain`/`BoxFit.cover` and optional horizontal mirroring. | `detection_overlay.dart` |
| 7 | **`InferenceController`** | `lib/core/pipeline/inference_controller.dart` | Single app-scoped coordinator owning `InferenceEngine`, active `ModelConfig`, `DetectionSettings`, and `ResultsManager`. Exposes unified `processImage()`, `processVideoFrames()`, and `processLiveFrame()` APIs so all input sources share one interpreter without redundant reinitialization. | Scattered across `main.dart`, `camera_screen.dart`, `video_inference_screen.dart` |
| 8 | **`DetectionSettings`** | `lib/core/settings/detection_settings.dart` + `lib/ui/widgets/settings_dialog.dart` | Shared configuration model & persistence (`confidence`, `iou`, `maxDetections`, `backend`, plus collapsible advanced overrides). Updates thresholds in-place inside the running isolate without reloading the model; reloads interpreter only when backend or model changes. | `DetectorSettings` in `model_config.dart`, `settings_dialog.dart` |
| 9 | **`ResultsManager`** | `lib/core/results/results_manager.dart` + `lib/core/metrics/memory_monitor.dart` + `lib/ui/widgets/results_panel.dart` | Aggregate total detections, per-class counts, active model, actual backend, inference latency breakdown, rolling video/live FPS, and Android RAM usage; render `ResultsPanel` and export CSV/JSON session logs. | New component (replaces ad-hoc status bars) |

### Shared Pipeline Data Flow (All Input Sources)

```text
┌───────────────────────────┐  ┌───────────────────────────┐  ┌────────────────────────────┐
│ A. Live UAV Stream        │  │ B. Gallery Image          │  │ C. Gallery Video           │
│  • DJI MSDKv5 Bridge      │  │  • ImagePicker (gallery)  │  │  • Snapframes batch        │
│  • Local Camera (test)    │  │  • Captured photo         │  │    frame extractor         │
└─────────────┬─────────────┘  └─────────────┬─────────────┘  └─────────────┬──────────────┘
              │ FrameInput (YUV/RGBA)        │ FrameInput (RGBA)            │ FrameInput (RGBA)
              └──────────────────────────────┼──────────────────────────────┘
                                             ▼
                    ┌─────────────────────────────────────────────────┐
                    │       InferenceController (App-Scoped)          │
                    │  • Single shared InferenceEngine (no reload on  │
                    │    screen switch; reload only on model/backend) │
                    │  • Backpressure gate for live frames            │
                    └────────────────────────┬────────────────────────┘
                                             ▼
                    ┌─────────────────────────────────────────────────┐
                    │   InferenceEngine (Background Dart Isolate)     │
                    │  1. Preprocessor  -> RGB, rotate, letterbox,    │
                    │                      normalize [0.0–1.0]        │
                    │  2. LiteRT Invoke -> XNNPACK (default) / GPU    │
                    │                      (auto fallback to XNNPACK) │
                    │  3. ModelAdapter  -> arch-specific tensor parse │
                    │  4. Postprocessor -> conf filter, conditional   │
                    │                      NMS, un-letterbox coords   │
                    └────────────────────────┬────────────────────────┘
                                             ▼
                    ┌─────────────────────────────────────────────────┐
                    │  DetectionRenderer  +  ResultsManager / Panel   │
                    │  • Boxes, class labels, scores                  │
                    │  • Total & per-class counts, model, actual      │
                    │    backend, latency (ms), FPS, RAM (MB)         │
                    │  • Optional CSV / JSON benchmark export         │
                    └─────────────────────────────────────────────────┘
```

### Target Directory Layout

```text
lib/
├── main.dart                                 # App bootstrap, owns ModelManager + InferenceController + ResultsManager
├── core/
│   ├── adapters/
│   │   ├── model_adapter.dart                # Abstract ModelAdapter & DecodedCandidates contract
│   │   ├── model_adapter_registry.dart       # Selects adapter from verified ModelDescriptor
│   │   ├── yolov8_adapter.dart               # Verified YOLOv8n adapter (gated by Phase 3 inspection)
│   │   ├── yolo11_adapter.dart               # Verified YOLO11n adapter (gated by Phase 3 inspection)
│   │   ├── yolo26_adapter.dart               # Verified YOLO26n adapter (gated by Phase 3 inspection)
│   │   └── generic_yolo_adapter.dart         # Fallback adapter for custom user-trained YOLO models
│   ├── metrics/
│   │   ├── memory_monitor.dart               # Android MethodChannel (PSS/NativeHeap) + Dart RSS
│   │   └── benchmark_exporter.dart           # CSV & JSON session metric serializer + file export
│   ├── models/
│   │   ├── model_config.dart                 # ModelConfig, TensorDescriptor, ValidationReport
│   │   ├── model_inspector.dart              # LiteRT tensor inspection + FP32 check + metadata merge
│   │   ├── model_manager.dart                # Local library storage, import/export, activation, cleanup
│   │   └── model_metadata.dart               # ZIP & appended JSON metadata parser
│   ├── pipeline/
│   │   ├── frame_input.dart                  # Unified FrameInput & image decoding helpers
│   │   ├── inference_controller.dart         # Shared pipeline orchestrator across all sources
│   │   ├── inference_engine.dart             # Long-lived LiteRT Isolate, backend fallback, live settings update
│   │   ├── postprocessor.dart                # Confidence filter, conditional class-wise NMS, coordinate mapping
│   │   └── preprocessor.dart                 # YUV/RGBA -> RGB, rotation, letterbox, 0.0-1.0 normalization
│   ├── results/
│   │   └── results_manager.dart              # Per-class counts, latency, FPS, RAM, session history
│   ├── settings/
│   │   └── detection_settings.dart           # Shared settings model & SharedPreferences persistence
│   └── sources/
│       ├── dji_uav_stream_source.dart        # Flutter client for DJI MSDKv5 native bridge
│       ├── video_detection_timeline.dart     # Timestamp sampling & binary-search timeline lookup
│       └── video_frame_extractor.dart        # VideoFrameExtractor interface & Snapframes implementation
└── ui/
    ├── screens/
    │   ├── home_screen.dart                  # Gallery image inference + navigation hub + ResultsPanel
    │   ├── model_library_screen.dart         # Import/inspect/switch/delete models + FP32 warnings + detail sheet
    │   ├── video_inference_screen.dart       # Recorded UAV video inference + Play/Pause/Stop + seek + ResultsPanel
    │   ├── uav_stream_screen.dart            # Live DJI MSDKv5 UAV video stream + connection status + ResultsPanel
    │   └── local_camera_screen.dart          # Built-in phone camera test source sharing InferenceController
    └── widgets/
        ├── detection_renderer.dart           # CustomPainter bounding boxes + labels + confidence
        ├── model_card.dart                   # Active model & backend summary card
        ├── results_panel.dart                # Total & per-class counts, backend, latency, FPS, RAM, export button
        └── settings_dialog.dart              # 4 core settings + collapsible Advanced section

android/app/src/main/kotlin/com/example/litert_test/
├── MainActivity.kt                           # Registers MemoryMetricsChannel + DjiStreamPlugin
├── MemoryMetricsChannel.kt                   # Reports Android PSS, native heap, available memory
└── dji/
    ├── DjiSdkManager.kt                      # MSDKv5 init, registration, product connect/disconnect events
    └── DjiVideoStreamBridge.kt               # CameraStreamManager SurfaceTexture + backpressure frame listener
```

---

## 3. Phased Development Roadmap

The phases strictly follow the project's development priorities while keeping the app compiling and tests green at every milestone.

---

### Phase 1: Modular Architecture & Shared Inference Pipeline

**Goal:** Refactor existing `lib/` into the 9-component layout and eliminate per-screen interpreter duplication by introducing an app-scoped `InferenceController`.

1. **Reorganize core modules** into `lib/core/{models,adapters,pipeline,settings,results,metrics,sources}` and `lib/ui/{screens,widgets}`.
2. **Build `InferenceEngine`** (evolved from `DetectionIsolate`):
   - Support two runtime control messages beyond `init` / `frame` / `dispose`:
     - `updateSettings`: updates `confidence`, `iou`, `maxDetections`, `normalization`, `outputOverride`, `scoreActivation` inside the live isolate **without closing/reloading the LiteRT interpreter**.
     - `reloadModel`: cleanly closes the previous `Interpreter`/`Delegate`/`InterpreterOptions` and loads a new model or backend inside the same worker isolate (or restarts cleanly on fatal error).
   - Return **actual active backend** in `ready` payload (`requestedBackend`, `activeBackend`, `fallbackOccurred`, `fallbackReason`) when `GPU` falls back to `XNNPACK`.
3. **Build `InferenceController`** (`ChangeNotifier` / `ValueListenable`):
   - Single instance owned at root (`MyApp` / `HomeScreen` scope) and injected into all screens.
   - Tracks `activeModel`, `settings`, `engineState` (`idle`, `loading`, `ready`, `error`), `activeBackend`, and delegates results to `ResultsManager`.
   - Exposes:
     - `ensureModelLoaded()` (no-op if same model + backend are already loaded — satisfies *avoid unnecessary model reinitialization*)
     - `runSingleFrame(FrameInput)` (for gallery images & sequential video frames)
     - `submitLiveFrame(FrameInput)` (non-blocking, drops frame if engine is busy — for live UAV & camera streams)
   - Only disposes the interpreter on app shutdown or explicit unload/model switch.
4. **Separate `Postprocessor` and `ModelAdapter` boundary** cleanly so `InferenceEngine` calls `Preprocessor.preprocess(...)` → `Interpreter.invoke()` → `Postprocessor.process(output, adapter, ...)`.
5. **Fix pre-existing widget test** in `test/widget_test.dart` (`tester.ensureVisible` before tapping `"Detect in Video"` on `360x640` viewport) and update imports across all existing unit tests.

**Deliverables & Verification:**
- `flutter analyze` passes with 0 issues.
- Unit tests verify `InferenceController` does not reload the engine when switching screens with the same model/backend, does reload on backend/model change, and updates thresholds in-place without reload.

---

### Phase 2: Model Management, Validation & Inspection (`ModelManager`)

**Goal:** Upgrade `ModelRepository` + `ModelInspector` into `ModelManager` with comprehensive metadata/tensor inspection, compatibility validation, FP32 warning UX, and detailed model inspection views.

1. **Enhance `ModelConfig` & `TensorDescriptor`**:
   - Capture full input/output tensor metadata: `inputShape`, `outputShape`, `inputType`, `outputType`, `quantizationScale`, `quantizationZeroPoint`, `isFp32`, `adapterId`, `validationWarnings`, `fileSizeBytes`, `importedAt`.
   - Preserve backward-compatible `toJson()` / `fromJson()` serialization and legacy `detector.model` migration.
2. **Compatibility Validation in `ModelInspector`**:
   - **Hard checks (reject import with actionable error):**
     - File fails to load in LiteRT `Interpreter.fromFile`.
     - Input tensor is not 4D image tensor (`[1, H, W, 3]` or `[1, 3, H, W]`).
     - Output tensor is not 3D detection tensor (or recognized multi-tensor YOLO layout if discovered in Phase 3).
   - **Soft warnings (allow import + display warning badge & banner):**
     - Input or output tensor dtype is not `float32` (e.g., `int8`, `uint8`, `float16`) — warn user that the research framework targets FP32 models.
     - No embedded labels found and no `labels.txt` paired yet.
     - Label count differs from inferred output class channels (for raw heads).
3. **Upgrade `ModelLibraryScreen`**:
   - Show model details per item: display name, file size, input shape & layout, output shape, dtype badge (`FP32` vs warning badge), resolved adapter name, label count, and any validation warnings.
   - Add a **Model Details / Inspection Sheet** displaying exact tensor shapes, dtypes, embedded metadata JSON fields (`task`, `imgsz`, `names`, `end2end`, `nms`), and a "Copy Inspection Report" button (directly useful for Phase 3!).
   - Support importing `.tflite` models, pairing/replacing `labels.txt`, activating/switching models (which triggers `InferenceController.setActiveModel(...)`), and deleting models cleanly (releasing native resources first if deleting the active model).

**Deliverables & Verification:**
- Unit tests for `ModelManager` covering import validation, FP32 vs quantized warning generation, custom label counts (including 4 rubber-leaf classes and 80 COCO classes), deletion of active model, and JSON round-trip persistence.

---

### Phase 3: Model Inspection Gate & YOLO Model Adapters (`ModelAdapter`)

**Goal:** Inspect the **actual exported FP32 LiteRT models** for **YOLOv8n**, **YOLO11n**, and **YOLO26n**, then implement verified `ModelAdapter` classes without modifying `InferenceEngine`.

#### 3A. Mandatory Pre-Adapter Inspection Gate

> [!IMPORTANT]
> Do **not** finalize adapter tensor shapes, coordinate scaling, score activation, or NMS flags until actual exported `.tflite` artifacts are inspected.

1. Create a lightweight inspection workflow (either a small Python/Dart inspection script in `tool/inspect_models.py` or using the Phase 2 in-app **Copy Inspection Report** screen on Android) and record verified findings in `docs/model_inspection_report.md`:
   - Exact Ultralytics version & export command used for each model (`YOLOv8n`, `YOLO11n`, `YOLO26n`).
   - Exact input tensor(s): shape (`[1, 640, 640, 3]` vs `[1, 3, 640, 640]`), dtype (`float32`), expected color order (RGB) and value range (`0.0–1.0`).
   - Exact output tensor(s): count, shape(s), dtype (`float32`), channel ordering (`[1, C, N]` vs `[1, N, C]`), box format (`xywh` vs `xyxy`, normalized `0..1` vs pixel `0..640`), objectness presence, score range (probabilities vs logits), and whether NMS is built into the graph (`end2end`).
   - Embedded metadata keys (`names`, `imgsz`, `end2end`, `nms`, `task`, Ultralytics version/model name if present).

#### 3B. `ModelAdapter` Architecture & Registry

1. Define the `ModelAdapter` contract:
   ```dart
   abstract class ModelAdapter {
     String get id;
     String get displayName;
     bool get requiresNms;
     bool matches(ModelConfig config);
     List<RawCandidate> decodeOutput({
       required Float32List output,
       required ModelConfig config,
       required DetectionSettings settings,
     });
   }
   ```
2. Implement `ModelAdapterRegistry` to resolve the adapter purely from inspected `ModelConfig` (metadata + tensor shapes + optional user override in Advanced settings):
   - **`YoloV8Adapter`** — configured strictly from inspected YOLOv8n FP32 export.
   - **`Yolo11Adapter`** — configured strictly from inspected YOLO11n FP32 export.
   - **`Yolo26Adapter`** — configured strictly from inspected YOLO26n FP32 export (e.g., end-to-end NMS-free vs raw head as verified by inspection).
   - **`GenericYoloAdapter`** — fallback for compatible custom user-trained YOLO models.
3. Wire `Postprocessor` to:
   - Call `adapter.decodeOutput(...)`
   - Filter by `settings.confidence`
   - Run class-wise NMS (`settings.iou`, `settings.maxDetections`) **only when `adapter.requiresNms` is true** (otherwise sort by score and cap at `settings.maxDetections`)
   - Un-letterbox bounding boxes back to original image pixel dimensions and clamp within bounds.

**Deliverables & Verification:**
- `docs/model_inspection_report.md` populated from actual exported models.
- Dedicated unit tests per adapter (`yolov8_adapter_test.dart`, `yolo11_adapter_test.dart`, `yolo26_adapter_test.dart`) using verified tensor fixtures, confirming exact box coordinates, class IDs, scores, and NMS behavior.

---

### Phase 4: Gallery Image Inference & Validation (`HomeScreen`)

**Goal:** Connect `HomeScreen` gallery image detection to the shared `InferenceController`, `DetectionRenderer`, and `ResultsPanel`.

1. Route gallery image selection through `cameraFrameFromImageFile` → `InferenceController.runSingleFrame(...)`.
2. Render detections using `DetectionRenderer` (`BoxFit.contain`, `mirror: false`) aligned with the preview image.
3. Attach the **`ResultsPanel`** below the image preview showing:
   - Total detected leaflets/objects
   - Per-class count breakdown (e.g., Powdery mildew, Colletotrichum, Pestalotiopsis, Healthy — or active model's class list)
   - Active model name & adapter
   - Actual active backend (CPU/XNNPACK/GPU)
   - Inference latency (total + preprocess/invoke/decode ms) and current RAM usage
4. Automatically re-run inference on the currently displayed image when switching models or saving updated `DetectionSettings`.

**Deliverables & Verification:**
- Widget tests validating image status, per-class counts rendering, and automatic refresh when settings or active model change.
- Manual on-device validation with sample rubber leaf images comparing predicted boxes against desktop Ultralytics reference outputs (IoU & score parity check).

---

### Phase 5: Recorded UAV Video Detection (`VideoInferenceScreen`)

**Goal:** Upgrade `VideoInferenceScreen` to use the shared `InferenceController`, add full playback controls (**Play, Pause, Stop** + scrubber), track processing FPS, and display synchronized `ResultsPanel` metrics.

1. **Shared pipeline integration**:
   - Remove per-screen `DetectionIsolate.start()` / `dispose()`; call `InferenceController.ensureModelLoaded()` and feed extracted frames through `InferenceController.runSingleFrame(...)`.
   - Maintain cancellation safety (`_cancelled` flag + cooperative check between batches) without disposing the shared interpreter.
2. **Playback controls**:
   - **Play / Pause** toggle button.
   - **Stop** button: pauses playback and seeks cleanly back to `Duration.zero`, resetting displayed frame detections to `0:00`.
   - Interactive **timeline seek slider** + current/total timestamp display.
   - Keep `WidgetsBindingObserver` pause-on-background behavior.
3. **Metrics & `ResultsPanel` integration**:
   - Measure actual **processing FPS** during batch extraction (`processedFrames / elapsedSeconds`) and per-frame inference latency.
   - As the video plays/scrubs, `ValueListenableBuilder<VideoPlayerValue>` looks up `_timeline.resultAt(position)` and updates both `DetectionRenderer` (`BoxFit.contain`) and `ResultsPanel` (live total & per-class counts for the current video timestamp, plus overall video processing FPS & mean latency).

**Deliverables & Verification:**
- Unit & widget tests with an injected fake `VideoFrameExtractor` and mock/stubbed `InferenceController` testing Play, Pause, Stop (seeks to `0:00`), timeline scrubbing, cancellation, and non-blocking UI updates.

---

### Phase 6: Live UAV Video Streaming (DJI MSDKv5) & Local Camera Test Source

**Goal:** Integrate real-time UAV video ingestion using **DJI Mobile SDK v5** on Android while retaining the existing phone camera screen as an offline/indoor test source — both feeding the exact same `InferenceController`.

#### 6A. Android Project & DJI MSDKv5 Setup

1. **Gradle & Manifest configuration** (`android/app/build.gradle.kts`, `android/build.gradle.kts`, `android/app/src/main/AndroidManifest.xml`):
   - Add DJI MSDKv5 Maven repository and dependencies (`com.dji:dji-sdk-v5-aircraft`, `com.dji:dji-sdk-v5-networkImp`, plus required `packaging` / `abiFilters` — e.g., `arm64-v8a` — and ProGuard rules).
   - Ensure `minSdk` / `compileSdk` / `ndkVersion` satisfy both `flutter_litert` and DJI MSDKv5 requirements (verify exact MSDKv5 `minSdk >= 23` compatibility during implementation).
   - Read `DJI_API_KEY` from `android/local.properties` (ensure `local.properties` remains gitignored) and inject `<meta-data android:name="com.dji.sdk.API_KEY" android:value="${djiApiKey}" />` via `manifestPlaceholders`. Add an `android/local.properties.example` note in docs.
   - Add required Android permissions for MSDKv5 USB/Wi-Fi/network communication (e.g., `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, USB accessory/host intent filter as required by MSDKv5).
2. **Native Kotlin Bridge**:
   - **`DjiSdkManager.kt`**:
     - Initializes `SDKManager.getInstance().init(applicationContext, callback)` once.
     - Streams lifecycle & connection events (`uninitialized`, `registering`, `registered`, `productConnected(modelName)`, `productDisconnected`, `error`) to Flutter via an `EventChannel`.
   - **`DjiVideoStreamBridge.kt`**:
     - Uses `MediaDataCenter.getInstance().cameraStreamManager`:
       - **Display path (zero-copy):** Creates a Flutter `TextureRegistry.SurfaceTextureEntry`, wraps its `SurfaceTexture` in an Android `Surface`, and attaches it via `cameraStreamManager.putCameraStreamSurface(componentIndex, surface, width, height, ScaleType.CENTER_INSIDE)`. Returns `textureId` to Flutter so Dart renders `<Texture textureId={id} />` smoothly at native frame rate.
       - **Inference path (backpressure-gated):** Attaches `cameraStreamManager.addFrameListener(componentIndex, FrameFormat.YUV420_888, listener)` (falling back to `RGBA_8888` if needed).
       - Uses an `AtomicBoolean` (`frameInFlight`) on the Android side: if Dart has not yet acknowledged the previous frame, incoming frames are dropped immediately in Kotlin **without allocating/copying byte arrays across the platform channel**, preventing GC spikes and UI freezes.
       - When ready, sends compact metadata + frame bytes over a binary channel / `EventChannel` to `DjiUavStreamSource`, which wraps it into `FrameInput` and calls `InferenceController.submitLiveFrame(...)`, then acknowledges readiness upon completion.
     - Releases surface and removes frame listener on stream stop, screen exit, or `AppLifecycleState.inactive`.

#### 6B. Flutter Screens (`UavStreamScreen` & `LocalCameraScreen`)

1. **`UavStreamScreen`** (`lib/ui/screens/uav_stream_screen.dart`):
   - Displays DJI SDK registration status, aircraft connection badge, and camera stream selector (if multiple camera indices exist).
   - Renders Flutter `Texture(textureId: ...)` stacked beneath `DetectionRenderer` (`BoxFit.contain` matching `ScaleType.CENTER_INSIDE`) and a collapsible/bottom **`ResultsPanel`** (total & per-class counts, latency, live FPS, RAM).
   - Provides clear empty/disconnected guidance when no DJI controller/aircraft is plugged in, plus a quick link to test with **Local Camera**.
2. **`LocalCameraScreen`** (refactored from `camera_screen.dart`):
   - Preserves phone camera live detection as an offline/indoor test source.
   - Refactored to consume the shared `InferenceController` instead of owning a private `DetectionIsolate`, and displays the same `ResultsPanel`.

**Deliverables & Verification:**
- Unit tests for `DjiUavStreamSource` (mocking `MethodChannel`/`EventChannel` connection states, frame delivery, and backpressure ack).
- Physical Android device + DJI aircraft/controller integration test verifying SDK registration, smooth video texture rendering, real-time detection overlay alignment, live FPS, and clean disconnect/background recovery.

---

### Phase 7: Shared Detection Settings & Backend Configuration (`DetectionSettings`)

**Goal:** Ensure all settings apply consistently across Image, Video, Live UAV Stream, and Local Camera without leaking or needlessly reloading native resources.

1. **Settings UI (`DetectorSettingsDialog`)**:
   - **Primary section** (always visible):
     - Confidence threshold (`0.05` – `0.95`, default `0.25`)
     - NMS IoU threshold (`0.10` – `0.90`, default `0.45`)
     - Max detections (`1` – `50`, default `10`)
     - Inference backend (`CPU with XNNPACK` default, `GPU (OpenGL/OpenCL)` with automatic XNNPACK/CPU fallback note, `CPU (no delegate)`)
   - **Expandable `Advanced` section** (`ExpansionTile`, collapsed by default):
     - Input normalization (`0.0–1.0` default, `-1.0–1.0`, `ImageNet`)
     - Output format override (`Auto-detect` default, `YOLO raw`, `YOLO end-to-end`)
     - Score activation (`Auto-detect` default, `Already probabilities`, `Apply sigmoid`)
2. **Consistent propagation**:
   - Saving settings persists via `SharedPreferences` and calls `InferenceController.updateSettings(newSettings)`.
   - If only thresholds/advanced decode options changed → send `updateSettings` to the running worker isolate (0 ms reload overhead).
   - If `accelerator` changed → reload LiteRT interpreter with the new delegate, verify `hasActiveDelegate`, fall back to XNNPACK if GPU fails, and update `ResultsManager` with the actual active backend.

**Deliverables & Verification:**
- Updated `settings_dialog_test.dart` and `detector_settings_test.dart` covering the 4 primary controls, collapsed Advanced section, persistence, and fallback backend status display.

---

### Phase 8: Performance Monitoring, Results Panel & Research Benchmark Export (`ResultsManager`)

**Goal:** Deliver research-grade observability for comparing **YOLOv8n**, **YOLO11n**, and **YOLO26n** across backends and input sources.

1. **Android RAM Monitoring (`MemoryMetricsChannel.kt` + `memory_monitor.dart`)**:
   - Native Android `MethodChannel` returning:
     - `totalPssKb` (`Debug.MemoryInfo.totalPss` — standard Android app memory footprint)
     - `nativeHeapAllocatedKb` (`Debug.getNativeHeapAllocatedSize() / 1024` — captures LiteRT & DJI native allocations)
     - `dalvikPssKb` / `otherPssKb`
   - Combined with Dart `ProcessInfo.currentRss` and sampled on a lightweight timer (e.g., every 1 second while active, paused when backgrounded).
2. **`ResultsManager` & `ResultsPanel`**:
   - Aggregates for every completed inference:
     - Total detected objects
     - Per-class counts (sorted/ordered by active model's labels, clearly showing the 4 rubber-leaf disease classes)
     - Active model name & adapter ID
     - Active inference backend (explicitly indicating fallback if GPU fell back to XNNPACK)
     - Latency metrics: `preprocessMs`, `inferenceMs`, `postprocessMs`, `totalMs` (+ rolling average for video/live)
     - Processing FPS (rolling window for live stream; overall batch processing FPS for recorded video)
     - Current & peak application RAM (MB)
3. **Research Benchmark Export (`BenchmarkExporter`)**:
   - Optional **"Record / Export Metrics"** control in `ResultsPanel`:
     - Records per-frame telemetry rows during an image batch, recorded video run, or live UAV session.
     - Exports to **CSV** (per-frame rows ready for Excel/Python/R thesis plots) and **JSON** (summary statistics: mean/median/p95 latency, FPS, peak RAM, model metadata, backend, total & per-class detections) into app-accessible storage / Android share sheet.

**Deliverables & Verification:**
- Unit tests for `ResultsManager` (per-class aggregation, rolling FPS, latency stats) and `BenchmarkExporter` (valid CSV header/escaping & JSON schema).
- On-device benchmark dry-run comparing XNNPACK vs GPU fallback across all 3 input sources, verifying RAM remains bounded (no memory leaks across repeated model switches and multi-minute streams).

---

## 4. Risk Register & Mitigations

| Risk | Impact | Mitigation |
| :--- | :--- | :--- |
| **DJI MSDKv5 & `flutter_litert` native library / ABI / NDK conflicts** | Build failures or runtime `UnsatisfiedLinkError` on Android. | Pin compatible `minSdk`, `abiFilters` (`arm64-v8a`), and `packaging.jniLibs` rules early in Phase 6A; test release APK build on real hardware. |
| **Unverified YOLO26n export format** | Wrong bounding boxes, missing detections, or duplicate boxes if NMS/coordinates assumed. | Enforce Phase 3A Inspection Gate before writing adapter code; write fixture tests against actual exported outputs. |
| **Memory growth during live UAV or video inference** | OOM crashes on mid-range Android devices. | Use native `AtomicBoolean` backpressure in `DjiVideoStreamBridge`, reuse buffers where possible, explicitly dispose `ui.Image`/`ui.Codec`, and monitor PSS/native heap continuously in Phase 8. |
| **GPU delegate silently failing or slowing down specific YOLO ops** | Misleading benchmark results or crashes. | Keep CPU+XNNPACK as primary default; check `interpreter.hasActiveDelegate` and catch native init exceptions to fall back to XNNPACK, surfacing the actual backend in `ResultsPanel` and exported logs. |
| **Accidental exposure of DJI App Key in Git** | Credential leak in public/thesis repo. | Keep key exclusively in gitignored `android/local.properties` via Gradle `manifestPlaceholders`. |

---

## 5. Verification Strategy & Definition of Done

1. **Automated Checks (every phase):**
   - `flutter analyze` — zero errors or lint warnings.
   - `flutter test` — all unit & widget tests passing (core pipeline, adapters, settings, repository, timeline, results/export, UI screens).
2. **Architectural Compliance Audit:**
   - Single `InferenceController` + single `InferenceEngine` shared across Gallery Image, Gallery Video, Live DJI UAV Stream, and Local Camera.
   - Switching between input screens does **not** trigger LiteRT `Interpreter.fromFile`.
   - Adding a new compatible YOLO `.tflite` + `labels.txt` works entirely at runtime with zero Dart source edits.
3. **On-Device Android Acceptance Tests:**
   - Import FP32 YOLOv8n, YOLO11n, and YOLO26n models + 4-class rubber leaf `labels.txt` and switch between them at runtime.
   - Validate non-FP32 model triggers a clear warning without crashing.
   - Run Gallery Image, Recorded UAV Video (Play/Pause/Stop + overlay sync), and Live DJI MSDKv5 UAV Stream (plus Local Camera fallback) through the same pipeline.
   - Verify CPU+XNNPACK default, GPU toggle with automatic fallback, live `ResultsPanel` metrics (total, per-class counts, latency, FPS, RAM), and CSV/JSON benchmark export.
