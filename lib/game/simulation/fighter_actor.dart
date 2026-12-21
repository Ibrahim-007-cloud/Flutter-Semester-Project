import 'dart:math' as math;

import '../../data/character_definitions.dart';
import 'arena_spec.dart';
import 'character_state.dart';
import 'fighter_intent.dart';

/// Pure-Dart simulation of one fighter: physics, state machine and health.
///
/// Rendering and networking only read this state (or snapshots of it), which
/// keeps combat logic testable and identical for the player, the bot and the
/// online host.
class FighterActor {
  FighterActor({
    required this.playerNumber,
    required this.definition,
    required this.arena,
    required double spawnX,
    required this.facing,
  })  : health = definition.stats.maxHealth,
        x = spawnX,
        y = arena.groundY;

  final int playerNumber;
  final CharacterDefinition definition;
  final ArenaSpec arena;

  double x;
  double y;

  /// Desired horizontal velocity from movement input.
  double vx = 0;
  double vy = 0;

  /// Extra decaying velocity from knockback.
  double knockbackVx = 0;

  bool grounded = true;

  /// +1 faces right, -1 faces left.
  int facing;

  int health;

  CharacterState state = CharacterState.idle;

  /// Seconds spent in the current state (used for attack windows, hit stun).
  double stateTime = 0;

  /// Seconds until the next attack may start.
  double cooldown = 0;

  /// Seconds of remaining invulnerability (hit stun + post-hit recovery).
  double invulnerable = 0;

  /// Whether the current attack has already connected with a victim.
  bool attackConnected = false;

  AttackSpec? currentAttack;

  /// Index of the active attack in [CharacterStats.attacks].
  int attackVariant = 0;

  int _attackCounter = 0;

  /// Bumped whenever the visible action changes; components use it to reset
  /// one-shot animations exactly once per state change.
  int stateVersion = 0;

  CharacterStats get stats => definition.stats;
  int get maxHealth => stats.maxHealth;
  double get scale => arena.scale;

  bool get alive => state != CharacterState.dead && health > 0;
  bool get isAttacking => state == CharacterState.attack && currentAttack != null;

  /// Visual token understood by the renderer, e.g. `idle`, `hit`,
  /// `attack:attack` or `attack:secondattack`.
  String get animToken {
    if (state == CharacterState.attack) {
      return 'attack:${currentAttack?.visualKey ?? 'attack'}';
    }
    return state.name;
  }

  /// Advances the fighter by [dt] seconds.
  void update(
    double dt, {
    required FighterIntent intent,
    required double opponentX,
  }) {
    if (dt <= 0 || state == CharacterState.dead) return;

    final s = arena.scale;
    stateTime += dt;
    cooldown = math.max(0, cooldown - dt);
    invulnerable = math.max(0, invulnerable - dt);

    // Finish timed states before accepting new input.
    if (state == CharacterState.hit && stateTime >= stats.hitStun) {
      _enterState(grounded ? CharacterState.idle : CharacterState.jump);
    } else if (state == CharacterState.attack &&
        stateTime >= (currentAttack?.duration ?? 0)) {
      _enterState(grounded ? CharacterState.idle : CharacterState.jump);
    }

    // Facing follows the opponent unless locked by an attack or hit stun.
    if (state != CharacterState.attack && state != CharacterState.hit) {
      if (opponentX > x) {
        facing = 1;
      } else if (opponentX < x) {
        facing = -1;
      }
    }

    final speed = stats.moveSpeed * s;
    final canControl = state == CharacterState.idle ||
        state == CharacterState.run ||
        state == CharacterState.jump;

    if (canControl) {
      if (state == CharacterState.jump || !grounded) {
        // Air control, no air attacks or double jumps.
        vx = intent.moveDir * speed * 0.8;
      } else if (intent.jumpPressed) {
        vy = -stats.jumpVelocity * s;
        grounded = false;
        vx = intent.moveDir * speed * 0.8;
        _enterState(CharacterState.jump);
      } else if (intent.attackPressed && cooldown <= 0) {
        _startAttack();
      } else if (intent.moveDir != 0) {
        vx = intent.moveDir * speed;
        _enterState(CharacterState.run);
      } else {
        vx = 0;
        _enterState(CharacterState.idle);
      }
    } else {
      vx = 0;
    }

    // Horizontal motion: movement + decaying knockback.
    x += (vx + knockbackVx) * dt;
    knockbackVx *= math.exp(-9 * dt);
    if (knockbackVx.abs() < 4 * s) knockbackVx = 0;
    _clampX();

    // Vertical motion and landing.
    final previousGrounded = grounded;
    final ground = arena.groundY;
    if (!grounded || vy < 0) {
      vy += stats.gravity * s * dt;
      y += vy * dt;
      if (y >= ground) {
        y = ground;
        vy = 0;
        grounded = true;
        if (state == CharacterState.jump && !previousGrounded) {
          _enterState(
            intent.moveDir != 0 ? CharacterState.run : CharacterState.idle,
          );
        }
      } else {
        grounded = false;
      }
    } else {
      y = ground;
      vy = 0;
    }
  }

  /// Immediately knocks the fighter out without an attack (forfeit / timeout).
  void forceKnockout() {
    health = 0;
    vx = 0;
    vy = 0;
    knockbackVx = 0;
    grounded = true;
    y = arena.groundY;
    invulnerable = 1e9;
    currentAttack = null;
    attackConnected = false;
    cooldown = 0;
    state = CharacterState.dead;
    stateTime = 0;
    stateVersion++;
  }

  /// Applies an attack hit. Returns the remaining health.
  int receiveHit({required int damage, required double knockbackVelocity}) {
    if (!alive) return health;
    health = math.max(0, health - damage);
    if (health <= 0) {
      // Fatal hit: switch straight to the dead animation and stop fighting.
      knockbackVx = 0;
      vy = 0;
      vx = 0;
      y = arena.groundY;
      grounded = true;
      invulnerable = 1e9;
      _enterState(CharacterState.dead);
    } else {
      knockbackVx = knockbackVelocity;
      vx = 0;
      invulnerable = stats.hitStun + stats.postHitInvulnerability;
      _enterState(CharacterState.hit);
    }
    return health;
  }

  void _startAttack() {
    final attacks = stats.attacks;
    final variant = _attackCounter % attacks.length;
    _attackCounter++;
    final spec = attacks[variant];
    currentAttack = spec;
    attackVariant = variant;
    attackConnected = false;
    cooldown = spec.cooldown;
    vx = 0;
    state = CharacterState.attack;
    stateTime = 0;
    stateVersion++;
  }

  void _enterState(CharacterState next) {
    if (state == next && next != CharacterState.attack) {
      return;
    }
    state = next;
    stateTime = 0;
    stateVersion++;
    if (next != CharacterState.attack) {
      currentAttack = null;
      attackConnected = false;
    }
  }

  void _clampX() {
    final halfWidth = stats.halfWidth * arena.scale;
    x = x.clamp(arena.minX + halfWidth, arena.maxX - halfWidth);
  }

  FighterSnapshot toSnapshot() => FighterSnapshot(
        x: x,
        y: y,
        facing: facing,
        health: health,
        state: state,
        animToken: animToken,
        stateTime: stateTime,
        grounded: grounded,
      );

  /// Overwrites the actor from a host snapshot (used by the online guest only).
  void applySnapshot(FighterSnapshot snapshot) {
    x = snapshot.x;
    y = snapshot.y;
    facing = snapshot.facing;
    health = snapshot.health;
    state = snapshot.state;
    stateTime = snapshot.stateTime;
    grounded = snapshot.grounded;
    if (state != CharacterState.attack) {
      currentAttack = null;
    }
    if (state != CharacterState.attack && state != CharacterState.hit) {
      attackConnected = false;
    }
    stateVersion++;
  }
}

double _round2(double value) => (value * 100).roundToDouble() / 100;

/// Network-friendly snapshot of one fighter.
class FighterSnapshot {
  const FighterSnapshot({
    required this.x,
    required this.y,
    required this.facing,
    required this.health,
    required this.state,
    required this.animToken,
    required this.stateTime,
    required this.grounded,
  });

  final double x;
  final double y;
  final int facing;
  final int health;
  final CharacterState state;
  final String animToken;
  final double stateTime;
  final bool grounded;

  Map<String, dynamic> toMap() => {
        'x': _round2(x),
        'y': _round2(y),
        'f': facing,
        'hp': health,
        'st': state.name,
        'tok': animToken,
        't': _round2(stateTime),
        'g': grounded,
      };

  static FighterSnapshot fromMap(Map<String, dynamic> map) {
    final stateName = (map['st'] ?? 'idle').toString();
    CharacterState state = CharacterState.idle;
    for (final candidate in CharacterState.values) {
      if (candidate.name == stateName) {
        state = candidate;
        break;
      }
    }
    return FighterSnapshot(
      x: (map['x'] as num?)?.toDouble() ?? 0,
      y: (map['y'] as num?)?.toDouble() ?? 0,
      facing: (map['f'] as num?)?.toInt() ?? 1,
      health: (map['hp'] as num?)?.toInt() ?? 0,
      state: state,
      animToken: (map['tok'] ?? state.name).toString(),
      stateTime: (map['t'] as num?)?.toDouble() ?? 0,
      grounded: map['g'] as bool? ?? true,
    );
  }
}
