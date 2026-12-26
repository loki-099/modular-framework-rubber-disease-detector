import 'dart:convert';

enum ModelInputLayout { nhwc, nchw }

enum DetectionHead { yoloRaw, yoloEndToEnd }

enum ScoreActivation { auto, probabilities, logits }

enum NormalizationPreset { zeroToOne, minusOneToOne, imagenet }

enum OutputOverride { auto, raw, endToEnd }

enum DetectorAccelerator {
  cpu('CPU'),
  xnnpack('XNNPACK'),
  gpu('GPU');

  const DetectorAccelerator(this.label);

  final String label;
}

class ModelConfig {
  const ModelConfig({
    required this.modelPath,
    required this.displayName,
    this.labelsPath,
    this.labels = const [],
    this.inputWidth = 640,
    this.inputHeight = 640,
    this.inputLayout = ModelInputLayout.nhwc,
    this.head = DetectionHead.yoloRaw,
    this.channels = 84,
    this.anchors = 8400,
    this.channelMajor = true,
    this.hasObjectness = false,
    this.metadataFound = false,
    this.task = 'detect',
    this.inputType = 'float32',
    this.outputType = 'float32',
  });

  final String modelPath;
  final String displayName;
  final String? labelsPath;
  final List<String> labels;
  final int inputWidth;
  final int inputHeight;
  final ModelInputLayout inputLayout;
  final DetectionHead head;
  final int channels;
  final int anchors;
  final bool channelMajor;
  final bool hasObjectness;
  final bool metadataFound;
  final String task;
  final String inputType;
  final String outputType;

  int get classCount {
    final offset = hasObjectness ? 5 : 4;
    return channels > offset ? channels - offset : labels.length;
  }

  String labelFor(int classId) {
    if (classId >= 0 && classId < labels.length) return labels[classId];
    return '$classId';
  }

  String get inputLayoutLabel =>
      inputLayout == ModelInputLayout.nhwc ? 'NHWC' : 'NCHW';

  String get headLabel =>
      head == DetectionHead.yoloRaw ? 'YOLO raw' : 'YOLO end-to-end';

  ModelConfig copyWith({
    String? modelPath,
    String? displayName,
    String? labelsPath,
    List<String>? labels,
    int? inputWidth,
    int? inputHeight,
    ModelInputLayout? inputLayout,
    DetectionHead? head,
    int? channels,
    int? anchors,
    bool? channelMajor,
    bool? hasObjectness,
    bool? metadataFound,
    String? task,
    String? inputType,
    String? outputType,
    bool clearLabels = false,
  }) {
    return ModelConfig(
      modelPath: modelPath ?? this.modelPath,
      displayName: displayName ?? this.displayName,
      labelsPath: clearLabels ? null : (labelsPath ?? this.labelsPath),
      labels: clearLabels ? const [] : (labels ?? this.labels),
      inputWidth: inputWidth ?? this.inputWidth,
      inputHeight: inputHeight ?? this.inputHeight,
      inputLayout: inputLayout ?? this.inputLayout,
      head: head ?? this.head,
      channels: channels ?? this.channels,
      anchors: anchors ?? this.anchors,
      channelMajor: channelMajor ?? this.channelMajor,
      hasObjectness: hasObjectness ?? this.hasObjectness,
      metadataFound: metadataFound ?? this.metadataFound,
      task: task ?? this.task,
      inputType: inputType ?? this.inputType,
      outputType: outputType ?? this.outputType,
    );
  }

  Map<String, dynamic> toJson() => {
    'modelPath': modelPath,
    'displayName': displayName,
    'labelsPath': labelsPath,
    'labels': labels,
    'inputWidth': inputWidth,
    'inputHeight': inputHeight,
    'inputLayout': inputLayout.name,
    'head': head.name,
    'channels': channels,
    'anchors': anchors,
    'channelMajor': channelMajor,
    'hasObjectness': hasObjectness,
    'metadataFound': metadataFound,
    'task': task,
    'inputType': inputType,
    'outputType': outputType,
  };

  factory ModelConfig.fromJson(Map<String, dynamic> json) {
    return ModelConfig(
      modelPath: json['modelPath'] as String? ?? '',
      displayName: json['displayName'] as String? ?? 'model.tflite',
      labelsPath: json['labelsPath'] as String?,
      labels: (json['labels'] as List<dynamic>? ?? const [])
          .map((label) => label.toString())
          .toList(growable: false),
      inputWidth: json['inputWidth'] as int? ?? 640,
      inputHeight: json['inputHeight'] as int? ?? 640,
      inputLayout: _enumByName(
        ModelInputLayout.values,
        json['inputLayout'] as String?,
        ModelInputLayout.nhwc,
      ),
      head: _enumByName(
        DetectionHead.values,
        json['head'] as String?,
        DetectionHead.yoloRaw,
      ),
      channels: json['channels'] as int? ?? 84,
      anchors: json['anchors'] as int? ?? 8400,
      channelMajor: json['channelMajor'] as bool? ?? true,
      hasObjectness: json['hasObjectness'] as bool? ?? false,
      metadataFound: json['metadataFound'] as bool? ?? false,
      task: json['task'] as String? ?? 'detect',
      inputType: json['inputType'] as String? ?? 'float32',
      outputType: json['outputType'] as String? ?? 'float32',
    );
  }

  String encode() => jsonEncode(toJson());

  static ModelConfig decode(String source) =>
      ModelConfig.fromJson(jsonDecode(source) as Map<String, dynamic>);

  static T _enumByName<T extends Enum>(
    List<T> values,
    String? name,
    T fallback,
  ) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return fallback;
  }
}

class DetectorSettings {
  const DetectorSettings({
    this.confidence = 0.25,
    this.iou = 0.45,
    this.maxDetections = 10,
    this.normalization = NormalizationPreset.zeroToOne,
    this.outputOverride = OutputOverride.auto,
    this.scoreActivation = ScoreActivation.auto,
    this.accelerator = DetectorAccelerator.xnnpack,
  });

  final double confidence;
  final double iou;
  final int maxDetections;
  final NormalizationPreset normalization;
  final OutputOverride outputOverride;
  final ScoreActivation scoreActivation;
  final DetectorAccelerator accelerator;

  DetectorSettings copyWith({
    double? confidence,
    double? iou,
    int? maxDetections,
    NormalizationPreset? normalization,
    OutputOverride? outputOverride,
    ScoreActivation? scoreActivation,
    DetectorAccelerator? accelerator,
  }) {
    return DetectorSettings(
      confidence: confidence ?? this.confidence,
      iou: iou ?? this.iou,
      maxDetections: maxDetections ?? this.maxDetections,
      normalization: normalization ?? this.normalization,
      outputOverride: outputOverride ?? this.outputOverride,
      scoreActivation: scoreActivation ?? this.scoreActivation,
      accelerator: accelerator ?? this.accelerator,
    );
  }

  Map<String, dynamic> toJson() => {
    'confidence': confidence,
    'iou': iou,
    'maxDetections': maxDetections,
    'normalization': normalization.name,
    'outputOverride': outputOverride.name,
    'scoreActivation': scoreActivation.name,
    'accelerator': accelerator.name,
  };

  factory DetectorSettings.fromJson(Map<String, dynamic> json) {
    return DetectorSettings(
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.25,
      iou: (json['iou'] as num?)?.toDouble() ?? 0.45,
      maxDetections: json['maxDetections'] as int? ?? 10,
      normalization: ModelConfig._enumByName(
        NormalizationPreset.values,
        json['normalization'] as String?,
        NormalizationPreset.zeroToOne,
      ),
      outputOverride: ModelConfig._enumByName(
        OutputOverride.values,
        json['outputOverride'] as String?,
        OutputOverride.auto,
      ),
      scoreActivation: ModelConfig._enumByName(
        ScoreActivation.values,
        json['scoreActivation'] as String?,
        ScoreActivation.auto,
      ),
      accelerator: ModelConfig._enumByName(
        DetectorAccelerator.values,
        json['accelerator'] as String?,
        DetectorAccelerator.xnnpack,
      ),
    );
  }

  String encode() => jsonEncode(toJson());

  static DetectorSettings decode(String source) =>
      DetectorSettings.fromJson(jsonDecode(source) as Map<String, dynamic>);
}

ModelConfig effectiveModelConfig(ModelConfig model, DetectorSettings settings) {
  switch (settings.outputOverride) {
    case OutputOverride.auto:
      return model;
    case OutputOverride.raw:
      if (model.head != DetectionHead.yoloRaw && model.channels != 6) {
        return model.copyWith(head: DetectionHead.yoloRaw);
      }
      return model;
    case OutputOverride.endToEnd:
      if (model.channels == 6) {
        return model.copyWith(head: DetectionHead.yoloEndToEnd);
      }
      return model;
  }
}
