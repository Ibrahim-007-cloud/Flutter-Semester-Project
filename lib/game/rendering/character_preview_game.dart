import 'dart:ui' show Color;

import 'package:flame/components.dart';
import 'package:flame/game.dart';

import '../../data/character_definitions.dart';
import 'character_animations.dart';
import 'fighter_component.dart';
import 'fighter_shadow.dart';

/// Small self-contained Flame game used by menus and the character selection
/// screen to show a prominent animated preview, completely independent from
/// gameplay simulation and networking.
class CharacterPreviewGame extends FlameGame {
  CharacterPreviewGame({required this.characterId});

  final CharacterId characterId;

  /// Virtual resolution of the preview stage. It keeps a fixed 18:13 aspect
  /// ratio and is scaled up by [FixedResolutionViewport] with nearest-neighbour
  /// sprite filtering, so pixel art stays crisp.
  static const double stageWidth = 360;
  static const double stageHeight = 260;

  FighterComponent? _fighter;

  @override
  Color backgroundColor() => const Color(0x00000000);

  @override
  Future<void> onLoad() async {
    final camera = CameraComponent.withFixedResolution(
      world: world,
      width: stageWidth,
      height: stageHeight,
    );
    camera.viewfinder.anchor = Anchor.topLeft;
    camera.viewfinder.position = Vector2.zero();
    add(camera);

    final animations = await CharacterAnimations.load(characterId);
    final idle = animations.actions['idle']!;
    final visibleNativeHeight = idle.frameHeight - idle.footGap;

    // Target ~155 virtual pixels of visible character regardless of how many
    // native pixels the sheet uses: effective scale = 155 / visibleHeight.
    final effectiveScale = 155 / visibleNativeHeight;
    final worldScale = effectiveScale / animations.baseScale;

    final shadow = FighterShadow()
      ..place(
        x: stageWidth / 2,
        groundY: 226,
        radiusX: 46,
        radiusY: 9,
        opacity: 0.5,
      );
    world.add(shadow);

    _fighter = FighterComponent(
      animations: animations,
      worldScale: worldScale,
    )..resetForRound(x: stageWidth / 2, y: 224, facing: 1);
    world.add(_fighter!);
  }

  /// Currently displayed animation token (for tests / debugging).
  String? get currentToken => _fighter?.token;
}
