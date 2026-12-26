import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_litert/flutter_litert.dart';

import '../theme/app_theme.dart';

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
      final className = _className(detection.cls);
      final color = AppTheme.colorForClass(detection.cls, className);
      final stroke = transform.scaleLength(2).clamp(1.75, 3.25).toDouble();
      final boxRRect = RRect.fromRectAndRadius(rect, const Radius.circular(4));

      canvas.drawRRect(
        boxRRect,
        Paint()
          ..color = color.withValues(alpha: 0.08)
          ..style = PaintingStyle.fill,
      );
      canvas.drawRRect(
        boxRRect,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );

      final label = _labelFor(detection, className);
      final textPainter = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            fontFeatures: kTabularFigures,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: math.max(0.0, size.width - 12));
      final labelWidth = textPainter.width + 10;
      final labelHeight = textPainter.height + 5;
      final preferredTop = rect.top - labelHeight - 2;
      final labelTop = preferredTop >= 0
          ? preferredTop
          : rect.top.clamp(0.0, math.max(0.0, size.height - labelHeight));
      final maxLeft = math.max(0.0, size.width - labelWidth);
      final labelLeft = rect.left.clamp(0.0, maxLeft).toDouble();
      final labelRect = Rect.fromLTWH(
        labelLeft,
        labelTop.toDouble(),
        labelWidth,
        labelHeight,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(labelRect, const Radius.circular(4)),
        Paint()..color = color.withValues(alpha: 0.94),
      );
      textPainter.paint(canvas, Offset(labelLeft + 5, labelTop + 2.5));
    }
  }

  String _className(int classId) {
    if (classId >= 0 && classId < labels.length) {
      return labels[classId];
    }
    return '$classId';
  }

  String _labelFor(Detection detection, String className) {
    final percent = (detection.score * 100).clamp(0, 100).toStringAsFixed(0);
    return '$className $percent%';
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
