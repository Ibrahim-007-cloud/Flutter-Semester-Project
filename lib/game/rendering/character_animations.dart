import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame/flame.dart';

import '../../data/character_definitions.dart';

/// A fully built Flame animation for one logical action, together with the
/// native frame metrics needed to anchor and scale it without stretching.
class BuiltAction {
  const BuiltAction({
    required this.animation,
    required this.frameWidth,
    required this.frameHeight,
    required this.anchorX,
    required this.footGap,
    required this.loop,
    required this.duration,
  });

  final SpriteAnimation animation;
  final double frameWidth;
  final double frameHeight;
  final double anchorX;
  final double footGap;
  final bool loop;
  final double duration;
}

/// Builds [SpriteAnimation]s for a character straight from the sprite sheet
/// metadata in [kCharacterDefinitions].
///
/// Frame cells are derived from the real image width divided by the frame
/// count stated in the file name, and every segment of a multi-sheet action
/// (for example the knight's two-part jump) is concatenated into one
/// animation.
class CharacterAnimations {
  CharacterAnimations({required this.definition, required this.actions});

  final CharacterDefinition definition;
  final Map<String, BuiltAction> actions;

  double get baseScale => definition.baseScale;

  /// Resolves an `animToken` from the simulation (`idle`, `attack:attack`,
  /// `attack:secondattack`, ...) to the matching built action.
  BuiltAction resolve(String token) {
    final key = token.startsWith('attack:') ? token.substring(7) : token;
    return actions[key] ?? actions['idle']!;
  }

  static final Map<CharacterId, Future<CharacterAnimations>> _cache = {};

  /// Loads (and caches) the animations for [id]. Sheets already present in
  /// Flame's image cache — shared between previews and gameplay — are reused.
  static Future<CharacterAnimations> load(CharacterId id) {
    final existing = _cache[id];
    if (existing != null) return existing;
    final future = _build(characterDefinition(id));
    _cache[id] = future;
    return future;
  }

  static Future<CharacterAnimations> _build(CharacterDefinition definition) async {
    try {
      final actions = <String, BuiltAction>{};
      for (final entry in definition.actions.entries) {
        final visual = entry.value;
        final frames = <SpriteAnimationFrame>[];
        double? frameWidth;
        double? frameHeight;
        var duration = 0.0;

        for (final segment in visual.segments) {
          final ui.Image image = await Flame.images.load(segment.asset);
          final fw = image.width / segment.sheetFrames;
          final fh = image.height.toDouble();
          frameWidth ??= fw;
          frameHeight ??= fh;
          for (var i = segment.firstFrame; i <= segment.resolvedLastFrame; i++) {
            final sprite = Sprite(
              image,
              srcPosition: Vector2(i * fw, 0),
              srcSize: Vector2(fw, fh),
            );
            frames.add(SpriteAnimationFrame(sprite, segment.stepTime));
            duration += segment.stepTime;
          }
        }

        actions[entry.key] = BuiltAction(
          animation: SpriteAnimation(frames, loop: visual.loop),
          frameWidth: frameWidth!,
          frameHeight: frameHeight!,
          anchorX: visual.anchorX,
          footGap: visual.footGap,
          loop: visual.loop,
          duration: duration,
        );
      }
      return CharacterAnimations(definition: definition, actions: actions);
    } catch (_) {
      _cache.remove(definition.id);
      rethrow;
    }
  }
}
