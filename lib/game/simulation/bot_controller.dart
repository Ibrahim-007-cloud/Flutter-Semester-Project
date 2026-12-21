import 'dart:math' as math;
import 'dart:math' show Random;

import 'character_state.dart';
import 'fighter_actor.dart';
import 'fighter_intent.dart';

enum BotDifficulty { easy, medium, hard }

BotDifficulty botDifficultyFromId(Object? value) {
  for (final difficulty in BotDifficulty.values) {
    if (difficulty.name == value) return difficulty;
  }
  return BotDifficulty.medium;
}

extension BotDifficultyInfo on BotDifficulty {
  String get label => switch (this) {
        BotDifficulty.easy => 'Easy',
        BotDifficulty.medium => 'Medium',
        BotDifficulty.hard => 'Hard',
      };

  String get description => switch (this) {
        BotDifficulty.easy => 'Slow reactions, forgiving spacing.',
        BotDifficulty.medium => 'Blocks, spaces and punishes mistakes.',
        BotDifficulty.hard => 'Fast reactions and relentless pressure.',
      };
}

/// Tunable numbers that define how a bot of a given difficulty behaves.
class BotProfile {
  const BotProfile({
    required this.thinkInterval,
    required this.reactionTime,
    required this.reactChance,
    required this.counterChance,
    required this.aggression,
    required this.attackIntervalMin,
    required this.attackIntervalMax,
    required this.jumpChance,
    required this.retreatTime,
    required this.spacingChance,
  });

  /// How often the bot re-evaluates its plan (seconds).
  final double thinkInterval;

  /// Delay before it reacts to an opponent's attack (seconds).
  final double reactionTime;

  /// Probability of noticing and responding to an opponent attack or hit.
  final double reactChance;

  /// Probability that a reaction is a counter-attack rather than a retreat.
  final double counterChance;

  /// Probability of attacking when in range and ready.
  final double aggression;

  /// Extra pause between attacks, on top of the fighter's own cooldown.
  final double attackIntervalMin;
  final double attackIntervalMax;

  /// Probability of jumping during a think tick.
  final double jumpChance;

  /// How long the bot backs away when retreating.
  final double retreatTime;

  /// Probability of stepping out when the opponent is too close.
  final double spacingChance;

  static const Map<BotDifficulty, BotProfile> all = {
    BotDifficulty.easy: BotProfile(
      thinkInterval: 0.55,
      reactionTime: 0.55,
      reactChance: 0.20,
      counterChance: 0.0,
      aggression: 0.38,
      attackIntervalMin: 1.4,
      attackIntervalMax: 2.2,
      jumpChance: 0.05,
      retreatTime: 0.26,
      spacingChance: 0.10,
    ),
    BotDifficulty.medium: BotProfile(
      thinkInterval: 0.30,
      reactionTime: 0.30,
      reactChance: 0.58,
      counterChance: 0.35,
      aggression: 0.65,
      attackIntervalMin: 0.85,
      attackIntervalMax: 1.35,
      jumpChance: 0.11,
      retreatTime: 0.32,
      spacingChance: 0.30,
    ),
    BotDifficulty.hard: BotProfile(
      thinkInterval: 0.16,
      reactionTime: 0.16,
      reactChance: 0.88,
      counterChance: 0.60,
      aggression: 0.88,
      attackIntervalMin: 0.45,
      attackIntervalMax: 0.85,
      jumpChance: 0.15,
      retreatTime: 0.36,
      spacingChance: 0.40,
    ),
  };

  static BotProfile of(BotDifficulty difficulty) => all[difficulty]!;
}

/// Computer-controlled opponent that drives a regular [FighterActor] through
/// the exact same [FighterIntent] interface as a human player.
class BotController {
  BotController({required this.difficulty, Random? random})
      : profile = BotProfile.of(difficulty),
        _random = random ?? Random();

  final BotDifficulty difficulty;
  final BotProfile profile;
  final Random _random;

  double _thinkTimer = 0.35;
  double _attackWait = 0.4;
  bool _queuedAttack = false;
  bool _queuedJump = false;
  double _retreatTimer = 0;
  double _reactionTimer = 0;
  bool _reactingToAttack = false;
  bool _opponentWasAttacking = false;
  bool _wasInHitState = false;

  /// Clears transient plans; used between rounds/rematches.
  void reset() {
    _thinkTimer = 0.2 + _random.nextDouble() * 0.2;
    _attackWait = 0.3 + _random.nextDouble() * 0.25;
    _queuedAttack = false;
    _queuedJump = false;
    _retreatTimer = 0;
    _reactionTimer = 0;
    _reactingToAttack = false;
    _opponentWasAttacking = false;
    _wasInHitState = false;
  }

  FighterIntent nextIntent(
    double dt, {
    required FighterActor self,
    required FighterActor opponent,
  }) {
    if (!self.alive || !opponent.alive) return FighterIntent.none;
    final stepDt = dt.clamp(0.0, 0.1);

    final scale = self.arena.scale;
    final dx = opponent.x - self.x;
    final dist = dx.abs();
    final toward = dx >= 0 ? 1 : -1;
    final reach = self.stats.attacks.first.rangeEnd * scale;
    final engageRange = reach * 0.86;
    final threatRange =
        math.max(reach, opponent.stats.attacks.first.rangeEnd * scale) +
            34 * scale;
    final tooClose =
        (self.stats.halfWidth + opponent.stats.halfWidth) * scale + 8 * scale;

    _thinkTimer -= stepDt;
    _attackWait -= stepDt;
    _retreatTimer -= stepDt;
    _reactionTimer -= stepDt;

    // --- React to getting hit -------------------------------------------------
    final inHitState = self.state == CharacterState.hit;
    if (inHitState && !_wasInHitState) {
      _queuedAttack = false;
      _queuedJump = false;
      if (_random.nextDouble() < profile.reactChance) {
        _retreatTimer = profile.retreatTime + _random.nextDouble() * 0.12;
      }
    }
    _wasInHitState = inHitState;

    // --- React to the opponent starting an attack -----------------------------
    final opponentAttacking = opponent.state == CharacterState.attack;
    if (opponentAttacking &&
        !_opponentWasAttacking &&
        dist <= threatRange) {
      _reactingToAttack = _random.nextDouble() < profile.reactChance;
      _reactionTimer = profile.reactionTime;
    }
    _opponentWasAttacking = opponentAttacking;

    if (_reactingToAttack) {
      if (!opponentAttacking) {
        _reactingToAttack = false;
      } else if (_reactionTimer <= 0) {
        _reactingToAttack = false;
        final canCounter = self.cooldown <= 0 &&
            self.grounded &&
            self.state != CharacterState.attack &&
            self.state != CharacterState.hit &&
            dist <= reach * 1.05;
        if (canCounter && _random.nextDouble() < profile.counterChance) {
          _queuedAttack = true;
          _attackWait = _nextAttackInterval();
        } else {
          _retreatTimer = profile.retreatTime;
        }
      }
    }

    // --- Periodic decision making --------------------------------------------
    if (_thinkTimer <= 0) {
      _thinkTimer = profile.thinkInterval * (0.8 + _random.nextDouble() * 0.4);

      if (_retreatTimer <= 0 &&
          self.state != CharacterState.attack &&
          self.state != CharacterState.hit) {
        if (self.grounded && _random.nextDouble() < profile.jumpChance) {
          _queuedJump = true;
        }

        if (dist <= reach * 1.04) {
          // In striking range: attack when ready, otherwise maybe reset spacing.
          if (self.cooldown <= 0 &&
              _attackWait <= 0 &&
              _random.nextDouble() < profile.aggression) {
            _queuedAttack = true;
            _attackWait = _nextAttackInterval();
          } else if (dist < tooClose &&
              _random.nextDouble() < profile.spacingChance) {
            _retreatTimer = profile.retreatTime * 0.55;
          }
        }
      }
    }

    // --- Build this tick's intent --------------------------------------------
    final canAct = self.state == CharacterState.idle ||
        self.state == CharacterState.run ||
        self.state == CharacterState.jump;

    var move = 0;
    if (canAct) {
      if (_retreatTimer > 0) {
        move = -toward;
      } else if (dist > engageRange) {
        move = toward;
      }
    }

    var jump = false;
    if (_queuedJump) {
      _queuedJump = false;
      if (canAct && self.grounded) jump = true;
    }

    var attack = false;
    if (_queuedAttack) {
      _queuedAttack = false;
      if (canAct &&
          self.grounded &&
          self.cooldown <= 0 &&
          dist <= reach * 1.08) {
        attack = true;
      }
    }

    return FighterIntent(
      moveDir: move,
      jumpPressed: jump,
      attackPressed: attack,
    );
  }

  double _nextAttackInterval() {
    final span = profile.attackIntervalMax - profile.attackIntervalMin;
    return profile.attackIntervalMin + _random.nextDouble() * span;
  }
}
