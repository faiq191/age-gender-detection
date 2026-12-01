import 'package:flutter/material.dart';

/// The FaceScan mark: a rounded square, two eyes and a smile.
///
/// Drawn rather than shipped as an asset so it stays crisp at any size and
/// picks up the current accent colour in both themes.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 76, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _BrandMarkPainter(color)),
    );
  }
}

class _BrandMarkPainter extends CustomPainter {
  _BrandMarkPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final stroke = s * 0.0375;

    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;

    // Rounded square outline.
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      s - stroke,
      s - stroke,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(s * 0.25)),
      strokePaint,
    );

    // Eyes.
    final eyePaint = Paint()..color = color;
    canvas.drawCircle(Offset(s * 25 / 64, s * 27 / 64), s * 0.0375, eyePaint);
    canvas.drawCircle(Offset(s * 39 / 64, s * 27 / 64), s * 0.0375, eyePaint);

    // Smile.
    final smile = Path()
      ..moveTo(s * 24 / 64, s * 39 / 64)
      ..cubicTo(
        s * 26.4 / 64,
        s * 41.6 / 64,
        s * 29 / 64,
        s * 42.9 / 64,
        s * 32 / 64,
        s * 42.9 / 64,
      )
      ..cubicTo(
        s * 35 / 64,
        s * 42.9 / 64,
        s * 37.6 / 64,
        s * 41.6 / 64,
        s * 40 / 64,
        s * 39 / 64,
      );
    canvas.drawPath(smile, strokePaint);
  }

  @override
  bool shouldRepaint(_BrandMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}