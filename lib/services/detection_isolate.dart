import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_litert/native.dart';

import '../models/model_config.dart';
import 'detection_decoder.dart';
import 'yuv_preprocessor.dart';

class DetectionIsolate {
  DetectionIsolate._();

  final ReceivePort _receivePort = ReceivePort();
  final ReceivePort _errorPort = ReceivePort();
  final Map<int, Completer<DetectionResult>> _pending = {};
  Isolate? _isolate;
  SendPort? _sendPort;
  Completer<void>? _ready;
  Completer<void>? _disposed;
  bool _busy = false;
  bool _closed = false;
  int _nextId = 0;
  ModelConfig? _initialConfig;
  DetectorSettings? _initialSettings;

  static Future<DetectionIsolate> start({
    required ModelConfig config,
    required DetectorSettings settings,
  }) async {
    final instance = DetectionIsolate._();
    await instance._start(config, settings);
    return instance;
  }

  Future<void> _start(ModelConfig config, DetectorSettings settings) async {
    _initialConfig = config;
    _initialSettings = settings;
    _ready = Completer<void>();
    _receivePort.listen(_handleMessage);
    _errorPort.listen(_handleWorkerError);
    _isolate = await Isolate.spawn(
      _workerMain,
      _receivePort.sendPort,
      onError: _errorPort.sendPort,
      errorsAreFatal: true,
      debugName: 'yolo-detector',
    );
    try {
      await _ready!.future.timeout(const Duration(seconds: 30));
    } catch (_) {
      _isolate?.kill(priority: Isolate.immediate);
      _receivePort.close();
      _errorPort.close();
      rethrow;
    }
  }

  Future<DetectionResult?> detect(CameraFrame frame) {
    final sendPort = _sendPort;
    if (_closed || sendPort == null || _busy) return Future.value();
    _busy = true;
    final id = _nextId++;
    final completer = Completer<DetectionResult>();
    _pending[id] = completer;
    try {
      sendPort.send({
        'type': 'frame',
        'id': id,
        'bytes': TransferableTypedData.fromList([frame.bytes]),
        'width': frame.width,
        'height': frame.height,
        'strideCols': frame.strideCols,
        'conversion': frame.conversion.name,
        'rotation': frame.rotation?.name,
      });
    } catch (error) {
      _busy = false;
      _pending.remove(id);
      return Future.error(error);
    }
    return completer.future;
  }

  Future<void> dispose() async {
    if (_closed) return;
    _closed = true;
    _disposed = Completer<void>();
    _sendPort?.send({'type': 'dispose'});
    try {
      await _disposed!.future.timeout(const Duration(seconds: 2));
    } catch (_) {
      // The isolate may already have exited.
    }
    _isolate?.kill(priority: Isolate.immediate);
    _receivePort.close();
    _errorPort.close();
    _failAll(StateError('Detection isolate disposed.'));
  }

  void _handleMessage(Object? message) {
    if (message is SendPort) {
      _sendPort = message;
      final config = _initialConfig;
      final settings = _initialSettings;
      if (config == null || settings == null) {
        _ready?.completeError(
          StateError('Detection isolate was not configured.'),
        );
        return;
      }
      message.send({
        'type': 'init',
        'config': config.toJson(),
        'settings': settings.toJson(),
      });
      return;
    }
    if (message is! Map) return;
    final type = message['type'];
    if (type == 'ready') {
      if (!(_ready?.isCompleted ?? true)) _ready!.complete();
      return;
    }
    if (type == 'disposed') {
      if (!(_disposed?.isCompleted ?? true)) _disposed!.complete();
      return;
    }
    if (type == 'error') {
      final error = StateError(
        message['message']?.toString() ?? 'Worker error.',
      );
      final id = message['id'] as int?;
      if (id == null) {
        if (!(_ready?.isCompleted ?? true)) {
          _ready!.completeError(error);
        } else {
          _failAll(error);
        }
        return;
      }
      _busy = false;
      final completer = _pending.remove(id);
      completer?.completeError(error);
      return;
    }
    if (type == 'result') {
      final id = message['id'] as int?;
      if (id == null) return;
      _busy = false;
      final completer = _pending.remove(id);
      if (completer == null) return;
      final detections = (message['detections'] as List<dynamic>? ?? const [])
          .map((raw) {
            final item = raw as Map;
            final bbox = (item['bbox'] as List<dynamic>)
                .map((value) => (value as num).toDouble())
                .toList(growable: false);
            return Detection(
              cls: item['cls'] as int,
              score: (item['score'] as num).toDouble(),
              bboxXYXY: bbox,
            );
          })
          .toList(growable: false);
      completer.complete(
        DetectionResult(
          detections: detections,
          sourceWidth: message['sourceWidth'] as int,
          sourceHeight: message['sourceHeight'] as int,
          inferenceMicros: message['inferenceMicros'] as int,
          preprocessMicros: message['preprocessMicros'] as int,
          decodeMicros: message['decodeMicros'] as int,
        ),
      );
    }
  }

  void _handleWorkerError(Object? message) {
    final error = StateError('Detection worker failed: $message');
    if (!(_ready?.isCompleted ?? true)) {
      _ready!.completeError(error);
    } else {
      _failAll(error);
    }
  }

  void _failAll(Object error) {
    for (final completer in _pending.values) {
      if (!completer.isCompleted) completer.completeError(error);
    }
    _pending.clear();
    _busy = false;
  }
}

void _workerMain(SendPort mainSend) {
  _runWorker(mainSend);
}

({Interpreter interpreter, InterpreterOptions options, Delegate? delegate})
_createInterpreter(ModelConfig config, DetectorSettings settings) {
  final requested = settings.accelerator;
  final created = _createInterpreterFor(config, requested);
  if (requested == DetectorAccelerator.gpu &&
      !created.interpreter.hasActiveDelegate) {
    created.interpreter.close();
    created.delegate?.delete();
    created.options.delete();
    return _createInterpreterFor(config, DetectorAccelerator.xnnpack);
  }
  return created;
}

({Interpreter interpreter, InterpreterOptions options, Delegate? delegate})
_createInterpreterFor(ModelConfig config, DetectorAccelerator accelerator) {
  final (options, delegate) = InterpreterFactory.create(
    _performanceConfigFor(accelerator),
  );
  Interpreter? interpreter;
  try {
    interpreter = Interpreter.fromFile(
      File(config.modelPath),
      options: options,
    );
    return (interpreter: interpreter, options: options, delegate: delegate);
  } catch (_) {
    interpreter?.close();
    delegate?.delete();
    options.delete();
    rethrow;
  }
}

PerformanceConfig _performanceConfigFor(DetectorAccelerator accelerator) {
  final mode = switch (accelerator) {
    DetectorAccelerator.cpu => PerformanceMode.disabled,
    DetectorAccelerator.xnnpack => PerformanceMode.xnnpack,
    DetectorAccelerator.gpu => PerformanceMode.gpu,
  };
  return PerformanceConfig(mode: mode, numThreads: 2);
}

Future<void> _runWorker(SendPort mainSend) async {
  final commands = ReceivePort();
  mainSend.send(commands.sendPort);

  Interpreter? interpreter;
  InterpreterOptions? options;
  Delegate? delegate;
  ModelConfig? config;
  DetectorSettings? settings;

  Future<void> closeResources() async {
    interpreter?.close();
    interpreter = null;
    delegate?.delete();
    delegate = null;
    options?.delete();
    options = null;
  }

  await for (final message in commands) {
    if (message is! Map) continue;
    final type = message['type'];
    if (type == 'init') {
      try {
        config = ModelConfig.fromJson(
          Map<String, dynamic>.from(message['config'] as Map),
        );
        settings = DetectorSettings.fromJson(
          Map<String, dynamic>.from(message['settings'] as Map),
        );
        final created = _createInterpreter(config, settings);
        options = created.options;
        delegate = created.delegate;
        interpreter = created.interpreter;
        mainSend.send({'type': 'ready'});
      } catch (error) {
        mainSend.send({'type': 'error', 'message': '$error'});
        await closeResources();
        commands.close();
        return;
      }
      continue;
    }

    if (type == 'frame') {
      final id = message['id'] as int?;
      try {
        final activeInterpreter = interpreter;
        final activeConfig = config;
        final activeSettings = settings;
        if (activeInterpreter == null ||
            activeConfig == null ||
            activeSettings == null) {
          throw StateError('The detection model is not ready.');
        }

        final frame = CameraFrame(
          bytes: (message['bytes'] as TransferableTypedData)
              .materialize()
              .asUint8List(),
          width: message['width'] as int,
          height: message['height'] as int,
          strideCols: message['strideCols'] as int,
          conversion: _conversionByName(message['conversion'] as String?),
          rotation: _rotationByName(message['rotation'] as String?),
        );

        final preprocessWatch = Stopwatch()..start();
        final preprocessed = YuvPreprocessor.preprocess(
          frame,
          activeConfig,
          activeSettings.normalization,
        );
        preprocessWatch.stop();

        final inputTensor = activeInterpreter.getInputTensor(0);
        _setInput(inputTensor, preprocessed.input);

        final inferenceWatch = Stopwatch()..start();
        activeInterpreter.invoke();
        inferenceWatch.stop();

        final decodeWatch = Stopwatch()..start();
        final outputTensor = activeInterpreter.getOutputTensor(0);
        final output = _tensorToFloat32(outputTensor);
        final detections = DetectionDecoder.decode(
          output: output,
          config: activeConfig,
          settings: activeSettings,
          letterbox: preprocessed.letterbox,
          sourceWidth: preprocessed.sourceWidth,
          sourceHeight: preprocessed.sourceHeight,
        );
        decodeWatch.stop();

        mainSend.send({
          'type': 'result',
          'id': id,
          'detections': [
            for (final detection in detections)
              {
                'cls': detection.cls,
                'score': detection.score,
                'bbox': detection.bboxXYXY,
              },
          ],
          'sourceWidth': preprocessed.sourceWidth,
          'sourceHeight': preprocessed.sourceHeight,
          'inferenceMicros': inferenceWatch.elapsedMicroseconds,
          'preprocessMicros': preprocessWatch.elapsedMicroseconds,
          'decodeMicros': decodeWatch.elapsedMicroseconds,
        });
      } catch (error) {
        mainSend.send({'type': 'error', 'id': id, 'message': '$error'});
      }
      continue;
    }

    if (type == 'dispose') {
      await closeResources();
      mainSend.send({'type': 'disposed'});
      commands.close();
      return;
    }
  }
}

void _setInput(Tensor tensor, Float32List values) {
  switch (tensor.type) {
    case TensorType.float32:
      tensor.data = values.buffer.asUint8List(
        values.offsetInBytes,
        values.lengthInBytes,
      );
    case TensorType.int8:
      final scale = tensor.params.scale;
      final zeroPoint = tensor.params.zeroPoint;
      final quantized = Int8List(values.length);
      for (var i = 0; i < values.length; i++) {
        quantized[i] = (values[i] / scale + zeroPoint)
            .round()
            .clamp(-128, 127)
            .toInt();
      }
      tensor.data = quantized.buffer.asUint8List();
    case TensorType.uint8:
      final scale = tensor.params.scale;
      final zeroPoint = tensor.params.zeroPoint;
      final quantized = Uint8List(values.length);
      for (var i = 0; i < values.length; i++) {
        quantized[i] = (values[i] / scale + zeroPoint)
            .round()
            .clamp(0, 255)
            .toInt();
      }
      tensor.data = quantized;
    case TensorType.int16:
      final scale = tensor.params.scale;
      final zeroPoint = tensor.params.zeroPoint;
      final quantized = Int16List(values.length);
      for (var i = 0; i < values.length; i++) {
        quantized[i] = (values[i] / scale + zeroPoint)
            .round()
            .clamp(-32768, 32767)
            .toInt();
      }
      tensor.data = quantized.buffer.asUint8List();
    default:
      throw UnsupportedError('Unsupported input tensor type: ${tensor.type}.');
  }
}

Float32List _tensorToFloat32(Tensor tensor) {
  final data = tensor.data;
  switch (tensor.type) {
    case TensorType.float32:
      return Float32List.view(
        data.buffer,
        data.offsetInBytes,
        data.lengthInBytes ~/ 4,
      );
    case TensorType.int8:
      final source = Int8List.view(
        data.buffer,
        data.offsetInBytes,
        data.lengthInBytes,
      );
      final scale = tensor.params.scale;
      final zeroPoint = tensor.params.zeroPoint;
      return Float32List.fromList([
        for (final value in source) (value - zeroPoint) * scale,
      ]);
    case TensorType.uint8:
      final scale = tensor.params.scale;
      final zeroPoint = tensor.params.zeroPoint;
      return Float32List.fromList([
        for (final value in data) (value - zeroPoint) * scale,
      ]);
    case TensorType.int16:
      final source = Int16List.view(
        data.buffer,
        data.offsetInBytes,
        data.lengthInBytes ~/ 2,
      );
      final scale = tensor.params.scale;
      final zeroPoint = tensor.params.zeroPoint;
      return Float32List.fromList([
        for (final value in source) (value - zeroPoint) * scale,
      ]);
    default:
      throw UnsupportedError('Unsupported output tensor type: ${tensor.type}.');
  }
}

CameraFrameConversion _conversionByName(String? name) {
  for (final value in CameraFrameConversion.values) {
    if (value.name == name) return value;
  }
  return CameraFrameConversion.yuv2bgrNv21;
}

CameraFrameRotation? _rotationByName(String? name) {
  if (name == null) return null;
  for (final value in CameraFrameRotation.values) {
    if (value.name == name) return value;
  }
  return null;
}
