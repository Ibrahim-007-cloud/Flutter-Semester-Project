import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

/// Floating damage number spawned at the impact point in world space.
class FloatingDamageNumber extends PositionComponent {
  FloatingDamageNumber({
    required this.text,
    required this.color,
    required Vector2 position,
    this.life = 0.8,
    this.riseSpeed = 62,
    this.fontSize = 26,
  }) : super(position: position.clone(), priority: 100);

  final String text;
  final Color color;
  final double life;
  final double riseSpeed;
  final double fontSize;

  double _elapsed = 0;

  @override
  void update(double dt) {
    super.update(dt);
    _elapsed += dt;
    if (_elapsed >= life) {
      removeFromParent();
      return;
    }
    position.y -= riseSpeed * dt;
  }

  @override
  void render(Canvas canvas) {
    final progress = (_elapsed / life).clamp(0.0, 1.0);
    final alpha = (1 - progress * progress).clamp(0.0, 1.0);
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          color: color.withValues(alpha: alpha),
          shadows: [
            Shadow(
              color: Color.fromRGBO(0, 0, 0, 0.85 * alpha),
              offset: const Offset(2, 2),
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
  }
}
