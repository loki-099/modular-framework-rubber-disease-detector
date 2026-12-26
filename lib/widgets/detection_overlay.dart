import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_litert/flutter_litert.dart';

class DetectionOverlay extends StatelessWidget {
  const DetectionOverlay({
    super.key,
    required this.detections,
    required this.sourceWidth,
    required this.sourceHeight,
    required this.labels,
    required this.mirror,
    this.fit = BoxFit.cover,
  });

  final List<Detection> detections;
  final int sourceWidth;
  final int sourceHeight;
  final List<String> labels;
  final bool mirror;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        painter: _DetectionPainter(
          detections: detections,
          sourceWidth: sourceWidth,
          sourceHeight: sourceHeight,
          labels: labels,
          mirror: mirror,
          fit: fit,
        ),
      ),
    );
  }
}

class _DetectionPainter extends CustomPainter {
  _DetectionPainter({
    required this.detections,
    required this.sourceWidth,
    required this.sourceHeight,
    required this.labels,
    required this.mirror,
    required this.fit,
  });

  final List<Detection> detections;
  final int sourceWidth;
  final int sourceHeight;
  final List<String> labels;
  final bool mirror;
  final BoxFit fit;

  @override
  void paint(Canvas canvas, Size size) {
    if (detections.isEmpty || sourceWidth <= 0 || sourceHeight <= 0) return;
    final sourceW = sourceWidth.toDouble();
    final sourceH = sourceHeight.toDouble();
    final fitScale = fit == BoxFit.contain
        ? math.min(size.width / sourceW, size.height / sourceH)
        : math.max(size.width / sourceW, size.height / sourceH);
    final transform = CoverFitTransform(
      scale: fitScale,
      offsetX: (size.width - sourceW * fitScale) / 2,
      offsetY: (size.height - sourceH * fitScale) / 2,
      sourceWidth: sourceW,
      mirror: mirror,
    );

    for (final detection in detections) {
      final box = detection.bboxXYXY;
      final topLeft = transform.map(box[0], box[1]);
      final bottomRight = transform.map(box[2], box[3]);
      final rect = Rect.fromPoints(topLeft, bottomRight);
      final color = Colors.primaries[detection.cls % Colors.primaries.length];
      final stroke = transform.scaleLength(2).clamp(1.5, 4.0).toDouble();
      canvas.drawRect(
        rect,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );

      final label = _labelFor(detection);
      final textPainter = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: size.width);
      final labelWidth = textPainter.width + 10;
      final labelHeight = textPainter.height + 4;
      final labelTop = (rect.top - labelHeight)
          .clamp(0.0, size.height)
          .toDouble();
      final labelLeft = rect.left
          .clamp(0.0, size.width - labelWidth)
          .toDouble();
      final labelRect = Rect.fromLTWH(
        labelLeft,
        labelTop,
        labelWidth,
        labelHeight,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(labelRect, const Radius.circular(4)),
        Paint()..color = color.withValues(alpha: 0.9),
      );
      textPainter.paint(canvas, Offset(labelLeft + 5, labelTop + 2));
    }
  }

  String _labelFor(Detection detection) {
    final label = detection.cls >= 0 && detection.cls < labels.length
        ? labels[detection.cls]
        : '${detection.cls}';
    final percent = (detection.score * 100).clamp(0, 100).toStringAsFixed(0);
    return '$label $percent%';
  }

  @override
  bool shouldRepaint(covariant _DetectionPainter oldDelegate) {
    return oldDelegate.detections != detections ||
        oldDelegate.sourceWidth != sourceWidth ||
        oldDelegate.sourceHeight != sourceHeight ||
        oldDelegate.labels != labels ||
        oldDelegate.mirror != mirror ||
        oldDelegate.fit != fit;
  }
}
