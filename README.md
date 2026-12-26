# Modular Framework for Rubber Tree Disease Detection

A high-performance, modular Flutter application for real-time and offline object detection and plant disease diagnosis using **Google LiteRT** (TensorFlow Lite). Built specifically for rubber tree (*Hevea brasiliensis*) leaf and crop disease detection, with full support for custom computer vision models.

---

## 🌟 Key Features

- **Modular Model Management**: Dynamically import, configure, and switch between custom `.tflite` / `.litert` models at runtime without rebuilding the app.
- **Auto Metadata Inspection**: Reads TFLite Metadata automatically to extract labels, tensor dimensions, input layouts (`NHWC` / `NCHW`), and data types (`float32`, `uint8`, `int8`).
- **Real-Time Live Camera Inference**: Processes live camera streams using Dart `Isolates` to maintain a smooth 60 FPS UI while running deep learning inference in the background.
- **Multi-Source Detection**:
  - **Live Camera**: Real-time object detection with bounding box overlay and dynamic FPS counter.
  - **Single Image**: Run inference on images selected from the gallery or camera roll.
  - **Video Files**: Frame-by-frame video processing using `snapframes` with a synchronized timeline overlay.
- **YOLO & Custom Architecture Support**:
  - **YOLO Raw**: Supports YOLOv5, YOLOv8, YOLOv9, YOLOv10, and YOLOv11 output formats (channel-major and anchor-major matrices, with or without objectness score).
  - **YOLO End-to-End**: Direct tensor decoding for models with embedded Non-Maximum Suppression (NMS).
- **Hardware Acceleration**: Toggle between **CPU**, **XNNPACK**, and **GPU** delegates via Google LiteRT.
- **Customizable Post-Processing**: Adjustable confidence thresholds, IoU NMS thresholds, score activations (Sigmoid / Probabilities / Logits), and image normalization (0-1, -1..1, ImageNet).

---

## 🏗️ Technical Architecture

The application adopts a decoupled, isolate-driven architecture to isolate compute-heavy tensor operations from the main UI thread.

```
[ Camera Stream / Image / Video ]
               │
               ▼
   [ YUV420 Preprocessor ]
               │
               ▼
   [ DetectionIsolate (Background Isolate) ]
               │  └── Google LiteRT (TFLite Engine)
               │  └── YOLO Tensor Decoder & NMS
               ▼
   [ Main UI Thread / Detection Overlay ]
```

### Core Components

- **`DetectionIsolate`**: Runs model loading, input tensor normalization, inference, and NMS box filtering in a dedicated Dart background Isolate.
- **`YuvPreprocessor`**: Efficient C/Dart preprocessor converting raw Android camera YUV420 frames to RGB byte matrices.
- **`DetectionDecoder`**: Flexible post-processor capable of decoding raw tensor shapes into bounding boxes, class labels, and confidence scores.
- **`ModelRepository`**: Manages persistent storage of model files, metadata configurations, custom label files, and user detector settings.
- **`VideoFrameExtractor`**: Extracts discrete temporal frames from local video files for sequence inference.

---

## 📁 Directory Structure

```
lib/
├── main.dart                      # App entrypoint and Home Screen
├── camera_screen.dart             # Real-time live camera detection UI
├── video_inference_screen.dart    # Video file frame processing and timeline UI
├── model_library_screen.dart      # Custom model management & configuration UI
├── models/
│   └── model_config.dart          # Model configuration data structures & options
├── services/
│   ├── detection_decoder.dart     # YOLO tensor parser and NMS implementation
│   ├── detection_isolate.dart     # Isolate bridge for background inference
│   ├── image_frame.dart           # Image frame data wrappers
│   ├── model_inspector.dart       # LiteRT metadata inspection & model analyzer
│   ├── model_metadata.dart        # TFLite zip metadata parser
│   ├── model_repository.dart      # Persistent storage & settings manager
│   ├── video_detection_timeline.dart # Video frame tracking & synchronization
│   ├── video_frame_extractor.dart # Frame extraction strategy interface
│   └── yuv_preprocessor.dart      # YUV420 image format to RGB converter
└── widgets/
    ├── detection_overlay.dart     # Bounding box & label overlay painter
    ├── model_card.dart            # Model information & status card component
    └── settings_dialog.dart       # Detection parameters & accelerator settings
```

---

## 🛠️ Prerequisites & Setup

### Requirements
- **Flutter SDK**: `>=3.13.7`
- **Dart SDK**: `>=3.1`
- **Android**: API level 21 (Android 5.0) or higher, physical Android device recommended for camera and GPU acceleration tests.

### Installation

1. **Clone the repository**:
   ```bash
   git clone https://github.com/loki-099/modular-framework-rubber-disease-detector.git
   cd modular-framework-rubber-disease-detector
   ```

2. **Install Flutter dependencies**:
   ```bash
   flutter pub get
   ```

3. **Run on an Android device**:
   ```bash
   flutter run
   ```

---

## 📱 How to Use

### 1. Adding a Disease Detection Model
1. Open the app and tap **Model Library**.
2. Tap **Add Model** and pick a `.tflite` or `.litert` file from your device storage.
3. The app will automatically inspect the model metadata. If labels are not embedded, you can upload a `.txt` labels file.
4. Select **Use model** to set it as the active detector.

### 2. Live Camera Detection
1. On the main screen, select **Live Camera**.
2. Point your camera at rubber tree leaves or agricultural samples.
3. The overlay will draw bounding boxes around detected disease spots along with class labels and confidence percentages in real time.

### 3. Image & Video Analysis
- **Gallery Image**: Tap **Pick Image** to select a photo from your gallery for instant offline analysis.
- **Video Analysis**: Tap **Pick Video** to process a recorded video file frame-by-frame. The app provides an interactive timeline to review detections across time.

### 4. Tuning Settings
Tap the **Settings** icon to configure:
- **Confidence Threshold**: Minimum probability score required to display a detection (default: 25%).
- **NMS Threshold**: Overlap threshold for Non-Maximum Suppression (default: 45%).
- **Hardware Accelerator**: Switch between **CPU**, **XNNPACK**, and **GPU**.

---

## 🧪 Testing

The repository includes unit and widget tests covering post-processing decoders, preprocessors, and repository management:

```bash
flutter test
```

Key tests:
- `test/detection_decoder_test.dart`: Validates raw YOLO tensor decoding and NMS bounding box accuracy.
- `test/yuv_preprocessor_test.dart`: Tests YUV to RGB color space transformations.
- `test/model_repository_test.dart`: Tests model configuration persistence.

---

## 🧰 Dependencies

- **`flutter_litert`**: On-device machine learning inference engine powered by Google LiteRT.
- **`camera`**: Access to high-definition Android camera streams.
- **`video_player`**: Video playback engine.
- **`snapframes`**: High-performance video frame extraction.
- **`shared_preferences` & `path_provider`**: Local storage & model file management.

---

## 📄 License

Distributed under the MIT License. See `LICENSE` for details.
