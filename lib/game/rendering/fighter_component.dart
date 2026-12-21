import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../simulation/fighter_actor.dart';
import 'character_animations.dart';

/// Renders one fighter by mirroring the state of a [FighterActor] (offline and
/// online host) or by applying host snapshots (online guest).
///
/// Every action frame is drawn 1:1 in native pixels multiplied by a single
/// uniform scale, with nearest-neighbour filtering and no stretching. The
/// anchor is recomputed per action because each sheet has its own frame cell.
class FighterComponent extends SpriteAnimationComponent {
  FighterComponent({required this.animations, required this.worldScale})
      : super(
          autoResize: false,
          size: Vector2(animations.baseScale * worldScale, 1),
          priority: 20,
        ) {
    paint.filterQuality = FilterQuality.none;
  }

  final CharacterAnimations animations;

  /// Arena scale: 1.0 on level 1 (16 px tiles), 2.0 on level 2 (32 px tiles).
  final double worldScale;

  String? _token;
  int _facing = 1;
  double _flash = 0;
  double _targetX = 0;
  double _targetY = 0;
  bool _smooth = false;

  String? get token => _token;
  bool get smooth => _smooth;

  /// Enables position smoothing towards snapshot targets (guest mode).
  void setSmoothing(bool value) => _smooth = value;

  /// Exact sync from an authoritative simulation actor.
  void syncFromActor(FighterActor actor) {
    _smooth = false;
    position.setValues(actor.x, actor.y);
    _setFacing(actor.facing);
    applyToken(actor.animToken);
  }

  /// Sync from an online snapshot. In guest mode positions are interpolated.
  void applySnapshot(FighterSnapshot snapshot, {bool snapPosition = false}) {
    _targetX = snapshot.x;
    _targetY = snapshot.y;
    if (snapPosition || !_smooth) {
      position.setValues(_targetX, _targetY);
    }
    _setFacing(snapshot.facing);
    applyToken(snapshot.animToken);
  }

  /// Places the view back at the spawn point with a fresh idle animation.
  void resetForRound({required double x, required double y, required int facing}) {
    _flash = 0;
    _token = null;
    position.setValues(x, y);
    _setFacing(facing);
    applyToken('idle');
  }

  /// Brief white hit flash overlay.
  void triggerFlash([double seconds = 0.14]) {
    _flash = math.max(_flash, seconds);
  }

  void _setFacing(int facing) {
    final f = facing >= 0 ? 1 : -1;
    if (_facing == f && scale.x.sign == f) return;
    _facing = f;
    scale.x = f.toDouble();
  }

  /// Switches the active animation when the simulation's token changed.
  /// Assigning a new animation creates a fresh ticker, so one-shot actions
  /// restart from frame zero and hold their final frame.
  void applyToken(String token) {
    if (_token == token && animation != null) return;
    _token = token;
    final built = animations.resolve(token);
    final effectiveScale = animations.baseScale * worldScale;
    size.setValues(
      built.frameWidth * effectiveScale,
      built.frameHeight * effectiveScale,
    );
    anchor = Anchor(
      built.anchorX / built.frameWidth,
      1 - built.footGap / built.frameHeight,
    );
    animation = built.animation;
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (_flash > 0) {
      _flash = math.max(0, _flash - dt);
    }
    if (_smooth) {
      final k = 1 - math.exp(-22 * dt);
      final dx = _targetX - position.x;
      final dy = _targetY - position.y;
      position.x = dx.abs() < 0.05 ? _targetX : position.x + dx * k;
      position.y = dy.abs() < 0.05 ? _targetY : position.y + dy * k;
    }
  }

  @override
  void render(Canvas canvas) {
    if (_flash > 0) {
      final alpha = (_flash / 0.14).clamp(0.0, 1.0);
      canvas.saveLayer(
        Rect.fromLTWH(0, 0, size.x, size.y),
        Paint()
          ..colorFilter = ColorFilter.mode(
            Color.fromRGBO(255, 255, 255, 0.8 * alpha),
            BlendMode.srcATop,
          ),
      );
      super.render(canvas);
      canvas.restore();
    } else {
      super.render(canvas);
    }
  }
}
