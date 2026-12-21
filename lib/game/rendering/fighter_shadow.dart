import 'dart:ui';

import 'package:flame/components.dart';

/// Soft elliptical ground shadow rendered below the fighters.
class FighterShadow extends PositionComponent {
  FighterShadow({super.priority = 5});

  double radiusX = 20;
  double radiusY = 5;
  double _opacity = 0.45;
  final Paint _paint = Paint();

  void place({
    required double x,
    required double groundY,
    required double radiusX,
    required double radiusY,
    required double opacity,
  }) {
    position.setValues(x, groundY);
    this.radiusX = radiusX;
    this.radiusY = radiusY;
    _opacity = opacity.clamp(0.0, 1.0);
  }

  @override
  void render(Canvas canvas) {
    if (_opacity <= 0.01) return;
    _paint.color = Color.fromRGBO(0, 0, 0, _opacity);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset.zero,
        width: radiusX * 2,
        height: radiusY * 2,
      ),
      _paint,
    );
  }
}
