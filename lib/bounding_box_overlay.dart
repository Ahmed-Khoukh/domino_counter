import 'package:flutter/material.dart';

class BoundingBoxOverlay extends StatelessWidget {
  const BoundingBoxOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _SquareHolePainter(),
      child: const SizedBox.expand(),
    );
  }
}

class _SquareHolePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // The background color with some transparency
    final paint = Paint()
      ..color = Colors.black54
      ..style = PaintingStyle.fill;

    // We want a clear rectangle in the middle where the user aligns dominos
    final boxWidth = size.width * 0.9;
    final boxHeight = size.height * 0.15; // Dominos in a row

    final rrect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width / 2, size.height / 2),
        width: boxWidth,
        height: boxHeight,
      ),
      const Radius.circular(16.0),
    );

    // Draw the dark background
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height)),
        Path()..addRRect(rrect),
      ),
      paint,
    );

    // Draw a border around the clear rectangle to make it obvious
    final borderPaint = Paint()
      ..color = Colors.greenAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0;

    canvas.drawRRect(rrect, borderPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
