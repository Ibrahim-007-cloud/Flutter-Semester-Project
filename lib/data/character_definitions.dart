import 'package:flutter/painting.dart';

/// The three playable fighters whose sprite sheets live in `assets/images/`.
enum CharacterId {
  knight,
  skeleton,
  warrior;

  String get id => name;

  static CharacterId fromId(Object? value) {
    for (final candidate in values) {
      if (candidate.name == value) return candidate;
    }
    return CharacterId.knight;
  }
}

/// One horizontal strip of frames inside a sprite sheet.
///
/// The frame size is derived from the real image dimensions:
/// `frameWidth = image.width / sheetFrames`, `frameHeight = image.height`.
class AnimationSegment {
  const AnimationSegment({
    required this.asset,
    required this.sheetFrames,
    required this.stepTime,
    this.firstFrame = 0,
    this.lastFrame,
  });

  /// File name inside `assets/images/`.
  final String asset;

  /// Total number of frames packed into the sheet (from the file name).
  final int sheetFrames;

  /// Seconds each frame is shown.
  final double stepTime;

  final int firstFrame;

  /// Inclusive last frame, defaults to the last frame of the sheet.
  final int? lastFrame;

  int get resolvedLastFrame => lastFrame ?? sheetFrames - 1;

  int get frameCount => resolvedLastFrame - firstFrame + 1;
}

/// How one action (idle, run, jump, ...) is drawn from one or more sheets.
class ActionVisual {
  const ActionVisual({
    required this.segments,
    required this.loop,
    required this.anchorX,
    this.footGap = 0,
  });

  final List<AnimationSegment> segments;
  final bool loop;

  /// Native-pixel x of the character's feet/body centre inside the frame cell.
  final double anchorX;

  /// Native-pixel transparent gap between the character's feet and the bottom
  /// of its frame cell.
  final double footGap;

  double get duration => segments.fold(
        0,
        (total, segment) => total + segment.stepTime * segment.frameCount,
      );
}

class AttackSpec {
  const AttackSpec({
    required this.visualKey,
    required this.damage,
    required this.rangeStart,
    required this.rangeEnd,
    required this.activeStart,
    required this.activeEnd,
    required this.duration,
    required this.cooldown,
    required this.knockback,
  });

  /// Key into [CharacterDefinition.actions] holding the attack animation.
  final String visualKey;

  final int damage;

  /// Hitbox starts/ends this many pixels in front of the attacker's feet
  /// (measured at level-1 scale, multiplied by the arena scale in game).
  final double rangeStart;
  final double rangeEnd;

  /// Active window relative to the start of the attack, in seconds.
  final double activeStart;
  final double activeEnd;

  /// Total attack animation length in seconds (facing is locked until then).
  final double duration;

  /// Minimum seconds between two attack starts.
  final double cooldown;

  /// Horizontal knockback velocity applied to a victim (level-1 scale).
  final double knockback;
}

class CharacterStats {
  const CharacterStats({
    required this.maxHealth,
    required this.moveSpeed,
    required this.jumpVelocity,
    required this.gravity,
    required this.halfWidth,
    required this.bodyHeight,
    required this.hitStun,
    required this.postHitInvulnerability,
    required this.attacks,
    required this.powerRating,
    required this.speedRating,
    required this.reachRating,
  });

  final int maxHealth;
  final double moveSpeed;
  final double jumpVelocity;
  final double gravity;

  /// Hurtbox half width in level-1 world units.
  final double halfWidth;

  /// Hurtbox height in level-1 world units.
  final double bodyHeight;

  final double hitStun;

  /// Extra invulnerability after hit stun ends.
  final double postHitInvulnerability;

  /// One entry = a single attack. Two entries = attacks alternate.
  final List<AttackSpec> attacks;

  /// 1..5 ratings used by the character select screen.
  final int powerRating;
  final int speedRating;
  final int reachRating;
}

class CharacterDefinition {
  const CharacterDefinition({
    required this.id,
    required this.displayName,
    required this.title,
    required this.description,
    required this.accentColor,
    required this.baseScale,
    required this.stats,
    required this.actions,
    this.fallbackNotes = const [],
  });

  final CharacterId id;
  final String displayName;
  final String title;
  final String description;
  final Color accentColor;

  /// Level-1 pixel scale applied to the native sprite frames so all three
  /// fighters appear roughly the same height in the arena.
  final double baseScale;

  final CharacterStats stats;

  /// Visual actions keyed by state name (`idle`, `run`, `jump`, `hit`, `dead`)
  /// and attack visual keys (`attack`, `secondattack`, ...).
  final Map<String, ActionVisual> actions;

  /// Documented substitutions for sprite sheets that do not exist.
  final List<String> fallbackNotes;

  double actionDuration(String key) => actions[key]!.duration;

  /// Preferred idle animation name for previews.
  String get idleKey => 'idle';
}

/// Sprite-sheet metadata verified against the files in `assets/images/`.
///
/// Frame counts are parsed from the sheet names and frame widths are
/// `image.width / frameCount`. Knight sheets are 120x80, Skeleton sheets vary
/// per animation (24..43 px wide, 32..37 px high), Warrior sheets are 69x48.
const Map<CharacterId, CharacterDefinition> kCharacterDefinitions = {
  CharacterId.knight: CharacterDefinition(
    id: CharacterId.knight,
    displayName: 'Knight',
    title: 'The Iron Vanguard',
    description:
        'A disciplined blade master with balanced speed, reach and damage. '
        'A reliable all-rounder for any duel.',
    accentColor: Color(0xFFE8E3D5),
    baseScale: 2.5,
    stats: CharacterStats(
      maxHealth: 100,
      moveSpeed: 205,
      jumpVelocity: 455,
      gravity: 1200,
      halfWidth: 15,
      bodyHeight: 88,
      hitStun: 0.30,
      postHitInvulnerability: 0.22,
      powerRating: 3,
      speedRating: 3,
      reachRating: 3,
      attacks: [
        AttackSpec(
          visualKey: 'attack',
          damage: 10,
          rangeStart: 14,
          rangeEnd: 84,
          activeStart: 0.12,
          activeEnd: 0.30,
          duration: 0.42,
          cooldown: 0.54,
          knockback: 250,
        ),
      ],
    ),
    actions: {
      'idle': ActionVisual(
        segments: [
          AnimationSegment(
            asset: 'knight_idle10.png',
            sheetFrames: 10,
            stepTime: 0.11,
          ),
        ],
        loop: true,
        anchorX: 55,
      ),
      'run': ActionVisual(
        segments: [
          AnimationSegment(
            asset: 'knight_run10.png',
            sheetFrames: 10,
            stepTime: 0.07,
          ),
        ],
        loop: true,
        anchorX: 55,
      ),
      // Two-part jump sequence: firstJump (3 frames) plays once, then the
      // animation automatically continues with secondJump (2 frames).
      'jump': ActionVisual(
        segments: [
          AnimationSegment(
            asset: 'knight_firstJump3.png',
            sheetFrames: 3,
            stepTime: 0.085,
          ),
          AnimationSegment(
            asset: 'knight_secondJump2.png',
            sheetFrames: 2,
            stepTime: 0.10,
          ),
        ],
        loop: false,
        anchorX: 55,
      ),
      'attack': ActionVisual(
        segments: [
          AnimationSegment(
            asset: 'knight_attack6.png',
            sheetFrames: 6,
            stepTime: 0.07,
          ),
        ],
        loop: false,
        anchorX: 56,
      ),
      'hit': ActionVisual(
        segments: [
          AnimationSegment(
            asset: 'knight_hit1.png',
            sheetFrames: 1,
            stepTime: 0.30,
          ),
        ],
        loop: false,
        anchorX: 56,
      ),
      'dead': ActionVisual(
        segments: [
          AnimationSegment(
            asset: 'knight_dead10.png',
            sheetFrames: 10,
            stepTime: 0.085,
          ),
        ],
        loop: false,
        anchorX: 56,
      ),
    },
  ),
  CharacterId.skeleton: CharacterDefinition(
    id: CharacterId.skeleton,
    displayName: 'Skeleton',
    title: 'The Bone Lancer',
    description:
        'A fragile-looking spear fighter with the longest reach in the game. '
        'Slow but punishing thrusts keep careless opponents at bay.',
    accentColor: Color(0xFFEDE6D2),
    baseScale: 3.0,
    stats: CharacterStats(
      maxHealth: 100,
      moveSpeed: 172,
      jumpVelocity: 440,
      gravity: 1180,
      halfWidth: 14,
      bodyHeight: 86,
      hitStun: 0.36,
      postHitInvulnerability: 0.22,
      powerRating: 3,
      speedRating: 2,
      reachRating: 5,
      attacks: [
        AttackSpec(
          visualKey: 'attack',
          damage: 11,
          rangeStart: 16,
          rangeEnd: 118,
          activeStart: 0.27,
          activeEnd: 0.56,
          duration: 0.702,
          cooldown: 0.94,
          knockback: 230,
        ),
      ],
    ),
    actions: {
      'idle': ActionVisual(
        segments: [
          AnimationSegment(
            asset: 'skeleton_idle11.png',
            sheetFrames: 11,
            stepTime: 0.09,
          ),
        ],
        loop: true,
        anchorX: 11.5,
        footGap: 1,
      ),
      // The skeleton ships a 13-frame `walk` sheet instead of `run`.
      'run': ActionVisual(
        segments: [
          AnimationSegment(
            asset: 'skeleton_walk13.png',
            sheetFrames: 13,
            stepTime: 0.065,
          ),
        ],
        loop: true,
        anchorX: 10.5,
        footGap: 1,
      ),
      // No skeleton jump sheet exists; idle frames carry the jump pose.
      'jump': ActionVisual(
        segments: [
          AnimationSegment(
            asset: 'skeleton_idle11.png',
            sheetFrames: 11,
            stepTime: 0.09,
          ),
        ],
        loop: true,
        anchorX: 11.5,
        footGap: 1,
      ),
      'attack': ActionVisual(
        segments: [
          AnimationSegment(
            asset: 'skeleton_attack18.png',
            sheetFrames: 18,
            stepTime: 0.039,
          ),
        ],
        loop: false,
        anchorX: 12.5,
        footGap: 1,
      ),
      'hit': ActionVisual(
        segments: [
          AnimationSegment(
            asset: 'skeleton_hit8.png',
            sheetFrames: 8,
            stepTime: 0.045,
          ),
        ],
        loop: false,
        anchorX: 14.5,
      ),
      'dead': ActionVisual(
        segments: [
          AnimationSegment(
            asset: 'skeleton_dead15.png',
            sheetFrames: 15,
            stepTime: 0.07,
          ),
        ],
        loop: false,
        anchorX: 19.5,
      ),
    },
    fallbackNotes: [
      'No skeleton jump sprite sheet: the idle animation is used while airborne.',
    ],
  ),
  CharacterId.warrior: CharacterDefinition(
    id: CharacterId.warrior,
    displayName: 'Warrior',
    title: 'The Crimson Duelist',
    description:
        'A fast, aggressive swordswoman who alternates between a quick slash '
        'and a heavier follow-up strike. Rewards relentless pressure.',
    accentColor: Color(0xFFE36B5B),
    baseScale: 2.9,
    stats: CharacterStats(
      maxHealth: 100,
      moveSpeed: 222,
      jumpVelocity: 468,
      gravity: 1200,
      halfWidth: 15,
      bodyHeight: 88,
      hitStun: 0.30,
      postHitInvulnerability: 0.22,
      powerRating: 4,
      speedRating: 4,
      reachRating: 3,
      attacks: [
        AttackSpec(
          visualKey: 'attack',
          damage: 10,
          rangeStart: 14,
          rangeEnd: 86,
          activeStart: 0.06,
          activeEnd: 0.24,
          duration: 0.36,
          cooldown: 0.48,
          knockback: 240,
        ),
        AttackSpec(
          visualKey: 'secondattack',
          damage: 13,
          rangeStart: 14,
          rangeEnd: 94,
          activeStart: 0.06,
          activeEnd: 0.24,
          duration: 0.36,
          cooldown: 0.62,
          knockback: 300,
        ),
      ],
    ),
    actions: {
      'idle': ActionVisual(
        segments: [
          AnimationSegment(
            asset: 'warrior_idle6.png',
            sheetFrames: 6,
            stepTime: 0.13,
          ),
        ],
        loop: true,
        anchorX: 26,
        footGap: 5,
      ),
      'run': ActionVisual(
        segments: [
          AnimationSegment(
            asset: 'warrior_run6.png',
            sheetFrames: 6,
            stepTime: 0.075,
          ),
        ],
        loop: true,
        anchorX: 31,
        footGap: 8,
      ),
      'jump': ActionVisual(
        segments: [
          AnimationSegment(
            asset: 'warrior_jump6.png',
            sheetFrames: 6,
            stepTime: 0.08,
          ),
        ],
        loop: false,
        anchorX: 33,
        footGap: 8,
      ),
      'attack': ActionVisual(
        segments: [
          AnimationSegment(
            asset: 'warrior_attack6.png',
            sheetFrames: 6,
            stepTime: 0.06,
          ),
        ],
        loop: false,
        anchorX: 26,
        footGap: 5,
      ),
      'secondattack': ActionVisual(
        segments: [
          AnimationSegment(
            asset: 'warrior_secondattack6.png',
            sheetFrames: 6,
            stepTime: 0.06,
          ),
        ],
        loop: false,
        anchorX: 26,
        footGap: 5,
      ),
      // No dedicated hit/dead sheets: the 6-frame `slide` sheet is used.
      'hit': ActionVisual(
        segments: [
          AnimationSegment(
            asset: 'warrior_slide6.png',
            sheetFrames: 6,
            stepTime: 0.05,
          ),
        ],
        loop: false,
        anchorX: 31,
        footGap: 8,
      ),
      'dead': ActionVisual(
        segments: [
          AnimationSegment(
            asset: 'warrior_slide6.png',
            sheetFrames: 6,
            stepTime: 0.09,
          ),
        ],
        loop: false,
        anchorX: 31,
        footGap: 8,
      ),
    },
    fallbackNotes: [
      'No warrior hit or dead sprite sheets: the slide sheet is used for both.',
    ],
  ),
};

CharacterDefinition characterDefinition(CharacterId id) =>
    kCharacterDefinitions[id]!;

/// Seconds a dead animation needs before the result overlay is shown.
double deadAnimationDuration(CharacterId id) =>
    characterDefinition(id).actionDuration('dead');
