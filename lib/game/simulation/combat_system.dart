import 'dart:math' as math;
import 'dart:ui';

import '../../data/character_definitions.dart';
import 'arena_spec.dart';
import 'character_state.dart';
import 'fighter_actor.dart';

/// A single landed hit, reported after damage has been applied.
class HitEvent {
  const HitEvent({
    required this.attackerPlayerNumber,
    required this.defenderPlayerNumber,
    required this.damage,
    required this.remainingHealth,
    required this.fatal,
    required this.x,
    required this.y,
    required this.attackVisualKey,
  });

  final int attackerPlayerNumber;
  final int defenderPlayerNumber;
  final int damage;
  final int remainingHealth;
  final bool fatal;

  /// World position of the impact (used for floating damage numbers).
  final double x;
  final double y;

  final String attackVisualKey;
}

class _PendingHit {
  const _PendingHit(this.attacker, this.defender, this.attack);

  final FighterActor attacker;
  final FighterActor defender;
  final AttackSpec attack;
}

/// Hitbox / hurtbox collision, damage and knockback resolution.
///
/// An attack only deals damage while its active window is running, only once
/// per attack, and only if the attacker's hitbox actually overlaps the
/// defender's hurtbox. Invulnerable or already-dead defenders are ignored.
class CombatSystem {
  const CombatSystem(this.arena);

  final ArenaSpec arena;

  Rect hurtboxOf(FighterActor fighter) {
    final s = arena.scale;
    final stats = fighter.stats;
    return Rect.fromLTRB(
      fighter.x - stats.halfWidth * s,
      fighter.y - stats.bodyHeight * s,
      fighter.x + stats.halfWidth * s,
      fighter.y,
    );
  }

  Rect hitboxOf(FighterActor attacker, AttackSpec attack) {
    final s = arena.scale;
    final near = attacker.x + attacker.facing * attack.rangeStart * s;
    final far = attacker.x + attacker.facing * attack.rangeEnd * s;
    final top = attacker.y - attacker.stats.bodyHeight * s * 0.86;
    final bottom = attacker.y - attacker.stats.bodyHeight * s * 0.02;
    return Rect.fromLTRB(math.min(near, far), top, math.max(near, far), bottom);
  }

  bool isInActiveWindow(FighterActor attacker) {
    final attack = attacker.currentAttack;
    if (attacker.state != CharacterState.attack || attack == null) return false;
    return attacker.stateTime >= attack.activeStart &&
        attacker.stateTime <= attack.activeEnd;
  }

  /// Resolves combat for both fighters for one tick.
  ///
  /// Both attacks are evaluated before damage is applied so that two
  /// simultaneous hits can result in a double knockout (a draw).
  List<HitEvent> resolve(FighterActor p1, FighterActor p2) {
    final pending = <_PendingHit>[];

    void collect(FighterActor attacker, FighterActor defender) {
      if (attacker.state != CharacterState.attack) return;
      if (attacker.attackConnected) return;
      final attack = attacker.currentAttack;
      if (attack == null) return;
      if (!isInActiveWindow(attacker)) return;
      if (!defender.alive) return;
      if (defender.invulnerable > 0 || defender.state == CharacterState.hit) {
        return;
      }
      if (!hitboxOf(attacker, attack).overlaps(hurtboxOf(defender))) return;
      pending.add(_PendingHit(attacker, defender, attack));
    }

    collect(p1, p2);
    collect(p2, p1);

    final events = <HitEvent>[];
    for (final hit in pending) {
      // A fighter can only land one hit per attack.
      if (hit.attacker.attackConnected) continue;
      hit.attacker.attackConnected = true;
      if (!hit.defender.alive) continue;

      final s = arena.scale;
      final remaining = hit.defender.receiveHit(
        damage: hit.attack.damage,
        knockbackVelocity: hit.attacker.facing * hit.attack.knockback * s,
      );
      events.add(
        HitEvent(
          attackerPlayerNumber: hit.attacker.playerNumber,
          defenderPlayerNumber: hit.defender.playerNumber,
          damage: hit.attack.damage,
          remainingHealth: remaining,
          fatal: remaining <= 0,
          x: hit.defender.x,
          y: hit.defender.y - hit.defender.stats.bodyHeight * s * 0.65,
          attackVisualKey: hit.attack.visualKey,
        ),
      );
    }
    return events;
  }
}
