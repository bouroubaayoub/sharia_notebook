import 'package:flutter/material.dart';
import '../models/models.dart';

class RuledLinesPainter extends CustomPainter {
  final double lineSpacing;
  final Color lineColor;
  final bool showMarginLine;

  const RuledLinesPainter({
    this.lineSpacing = 32.0,
    this.lineColor = const Color(0xFFE0E6ED),
    this.showMarginLine = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 1;
    for (double y = lineSpacing; y < size.height; y += lineSpacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }

    if (showMarginLine) {
      final marginPaint = Paint()
        ..color = const Color(0xFFE8B4B8).withOpacity(0.55)
        ..strokeWidth = 1.1;
      // Right margin line for RTL Arabic A4 notebook.
      final x = size.width - 28;
      if (x > 0) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), marginPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant RuledLinesPainter oldDelegate) =>
      oldDelegate.lineSpacing != lineSpacing ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.showMarginLine != showMarginLine;
}

class InkStrokesPainter extends CustomPainter {
  final List<DrawingStroke> strokes;
  final DrawingStroke? activeStroke;
  final Color pageBackgroundColor;

  const InkStrokesPainter({
    required this.strokes,
    this.activeStroke,
    this.pageBackgroundColor = Colors.white,
  });

  void _paintStroke(Canvas canvas, DrawingStroke stroke) {
    if (stroke.points.isEmpty) return;

    final paint = Paint()
      ..color = stroke.isEraser ? pageBackgroundColor : Color(stroke.color)
      ..strokeWidth = stroke.isEraser ? stroke.strokeWidth * 3.5 : stroke.strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    if (stroke.points.length == 1) {
      final p = stroke.points.first;
      canvas.drawCircle(
        Offset(p.x, p.y),
        paint.strokeWidth / 2,
        paint..style = PaintingStyle.fill,
      );
      return;
    }

    final path = Path()..moveTo(stroke.points.first.x, stroke.points.first.y);
    for (int i = 1; i < stroke.points.length; i++) {
      final prev = stroke.points[i - 1];
      final curr = stroke.points[i];
      final midX = (prev.x + curr.x) / 2;
      final midY = (prev.y + curr.y) / 2;
      path.quadraticBezierTo(prev.x, prev.y, midX, midY);
    }
    final last = stroke.points.last;
    path.lineTo(last.x, last.y);
    canvas.drawPath(path, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (final s in strokes) {
      _paintStroke(canvas, s);
    }
    if (activeStroke != null) {
      _paintStroke(canvas, activeStroke!);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant InkStrokesPainter oldDelegate) => true;
}
