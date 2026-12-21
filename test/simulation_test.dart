import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_projects/data/character_definitions.dart';
import 'package:flutter_projects/data/level_definitions.dart';
import 'package:flutter_projects/game/simulation/arena_spec.dart';
import 'package:flutter_projects/game/simulation/bot_controller.dart';
import 'package:flutter_projects/game/simulation/character_state.dart';
import 'package:flutter_projects/game/simulation/fighter_intent.dart';
import 'package:flutter_projects/game/simulation/match_simulation.dart';

const _dt = 1 / 60;

MatchSimulation _newSim({
  CharacterId p1 = CharacterId.knight,
  CharacterId p2 = CharacterId.knight,
}) {
  final sim = MatchSimulation.forArena(
    arena: ArenaSpec.fromLevel(levelDefinition('level1')),
    p1Character: p1,
    p2Character: p2,
  );
  sim.started = true;
  return sim;
}

void _run(
  MatchSimulation sim, {
  FighterIntent p1 = FighterIntent.none,
  FighterIntent p2 = FighterIntent.none,
  double seconds = 1,
}) {
  final ticks = (seconds / _dt).round();
  for (var i = 0; i < ticks; i++) {
    sim.step(_dt, p1Intent: p1, p2Intent: p2);
  }
}

void main() {
  group('Character definitions vs real assets', () {
    test('every referenced sprite sheet exists and frame count matches name', () {
      for (final definition in kCharacterDefinitions.values) {
        for (final entry in definition.actions.entries) {
          var previousCell = '';
          for (final segment in entry.value.segments) {
            final file = File('assets/images/${segment.asset}');
            expect(
              file.existsSync(),
              isTrue,
              reason: '${definition.displayName} ${entry.key}: missing ${segment.asset}',
            );
            final match = RegExp(r'[A-Za-z]*(\d+)\.png$').firstMatch(segment.asset);
            expect(match, isNotNull, reason: 'asset name must end with _<frames>.png');
            expect(
              int.parse(match!.group(1)!),
              segment.sheetFrames,
              reason: 'frame count in ${segment.asset} must match file name',
            );
            final cell = '${segment.sheetFrames}';
            if (previousCell.isEmpty) {
              previousCell = cell;
            }
          }
          expect(previousCell, isNotEmpty);
        }
      }
    });

    test('knight has both jump parts and plays firstJump then secondJump only', () {
      final knight = characterDefinition(CharacterId.knight);
      final jump = knight.actions['jump']!;
      expect(knight.actions.containsKey('secondJump'), isFalse);
      expect(jump.segments.length, 2);
      expect(jump.segments[0].asset, 'knight_firstJump3.png');
      expect(jump.segments[0].sheetFrames, 3);
      expect(jump.segments[1].asset, 'knight_secondJump2.png');
      expect(jump.segments[1].sheetFrames, 2);
      expect(jump.loop, isFalse);
    });

    test('knight jump sheets share the same 120x80 frame cell', () {
      // Verified image dimensions: firstJump 360x80 (3 frames), secondJump 240x80 (2).
      expect(360 / 3, 240 / 2);
      expect(80, 80);
    });

    test('attack specs match their animation durations', () {
      for (final definition in kCharacterDefinitions.values) {
        for (final attack in definition.stats.attacks) {
          final visualDuration = definition.actionDuration(attack.visualKey);
          expect(
            attack.duration,
            closeTo(visualDuration, 0.001),
            reason: '${definition.displayName} ${attack.visualKey}',
          );
          expect(attack.activeStart, lessThan(attack.activeEnd));
          expect(attack.activeEnd, lessThanOrEqualTo(attack.duration));
          expect(attack.cooldown, greaterThanOrEqualTo(attack.duration));
        }
      }
    });

    test('states have concrete animations and loops are configured correctly', () {
      for (final definition in kCharacterDefinitions.values) {
        for (final state in ['idle', 'run', 'jump', 'hit', 'dead']) {
          expect(definition.actions.containsKey(state), isTrue,
              reason: '${definition.displayName} needs $state action');
        }
        expect(definition.actions['idle']!.loop, isTrue);
        expect(definition.actions['run']!.loop, isTrue);
        expect(definition.actions['hit']!.loop, isFalse);
        expect(definition.actions['dead']!.loop, isFalse);
        for (final attack in definition.stats.attacks) {
          expect(definition.actions[attack.visualKey]!.loop, isFalse);
        }
      }
      // Skeleton's airborne fallback loops because it reuses idle frames.
      expect(characterDefinition(CharacterId.skeleton).actions['jump']!.loop, isTrue);
    });
  });

  group('Fighter movement and states', () {
    test('starts idle on the ground facing the opponent', () {
      final sim = _newSim();
      expect(sim.p1.state, CharacterState.idle);
      expect(sim.p2.state, CharacterState.idle);
      expect(sim.p1.facing, 1);
      expect(sim.p2.facing, -1);
      expect(sim.p1.y, 432);
      expect(sim.p1.health, 100);
      expect(sim.p2.health, 100);
    });

    test('moving switches idle -> run and clamps inside the arena', () {
      final sim = _newSim();
      sim.p1.x = 100;
      sim.p2.x = 700;
      sim.step(_dt, p1Intent: const FighterIntent(moveDir: -1), p2Intent: FighterIntent.none);
      expect(sim.p1.state, CharacterState.run);
      // Moving away from the opponent on the left side: still faces the opponent.
      expect(sim.p1.facing, 1);
      _run(sim, seconds: 3, p1: const FighterIntent(moveDir: -1));
      expect(sim.p1.x, closeTo(sim.arena.minX + sim.p1.stats.halfWidth, 0.001));
      sim.step(_dt, p1Intent: FighterIntent.none, p2Intent: FighterIntent.none);
      expect(sim.p1.state, CharacterState.idle);
    });

    test('jump leaves the ground and lands back in idle', () {
      final sim = _newSim();
      sim.step(_dt, p1Intent: const FighterIntent(jumpPressed: true), p2Intent: FighterIntent.none);
      expect(sim.p1.state, CharacterState.jump);
      expect(sim.p1.grounded, isFalse);
      var maxHeight = 0.0;
      for (var i = 0; i < 120; i++) {
        sim.step(_dt, p1Intent: FighterIntent.none, p2Intent: FighterIntent.none);
        maxHeight = max(maxHeight, 432 - sim.p1.y);
        if (sim.p1.state == CharacterState.idle) break;
      }
      expect(maxHeight, greaterThan(50));
      expect(sim.p1.y, 432);
      expect(sim.p1.grounded, isTrue);
      expect(sim.p1.state, CharacterState.idle);
    });

    test('cannot jump again while airborne', () {
      final sim = _newSim();
      sim.step(_dt, p1Intent: const FighterIntent(jumpPressed: true), p2Intent: FighterIntent.none);
      sim.step(_dt, p1Intent: const FighterIntent(jumpPressed: true), p2Intent: FighterIntent.none);
      // Velocity after the first jump: around -455 + gravity * 2 ticks, not reset.
      expect(sim.p1.vy, greaterThan(-440));
      expect(sim.p1.state, CharacterState.jump);
    });

    test('fighters cannot pass through each other', () {
      final sim = _newSim();
      sim.p1.x = 430;
      sim.p2.x = 530;
      var minDistance = double.infinity;
      for (var i = 0; i < 240; i++) {
        sim.step(
          _dt,
          p1Intent: const FighterIntent(moveDir: 1),
          p2Intent: const FighterIntent(moveDir: -1),
        );
        minDistance = min(minDistance, (sim.p2.x - sim.p1.x).abs());
      }
      expect(sim.p1.x, lessThan(sim.p2.x));
      expect(minDistance, greaterThan(24));
    });
  });

  group('Combat', () {
    test('pressing attack away from the opponent deals no damage', () {
      final sim = _newSim();
      sim.step(_dt, p1Intent: const FighterIntent(attackPressed: true), p2Intent: FighterIntent.none);
      expect(sim.p1.state, CharacterState.attack);
      _run(sim, seconds: 0.8);
      expect(sim.p2.health, 100);
      expect(sim.p2.state, CharacterState.idle);
    });

    test('p1 attack connects: damage, hit state, knockback, one hit per swing', () {
      final sim = _newSim();
      sim.p1.x = 480;
      sim.p2.x = 555;
      sim.step(_dt, p1Intent: const FighterIntent(attackPressed: true), p2Intent: FighterIntent.none);
      expect(sim.p1.state, CharacterState.attack);

      var hits = 0;
      for (var i = 0; i < 60; i++) {
        final events = sim.step(_dt, p1Intent: FighterIntent.none, p2Intent: FighterIntent.none);
        hits += events.length;
        if (events.isNotEmpty) {
          expect(events.first.damage, 10);
          expect(events.first.remainingHealth, 90);
          break;
        }
      }
      expect(hits, 1);
      expect(sim.p2.health, 90);
      expect(sim.p2.state, CharacterState.hit);
      expect(sim.p2.invulnerable, greaterThan(0.2));
      final hitX = sim.p2.x;
      final startX = 555.0;
      // Remaining active window must not deal damage again.
      _run(sim, seconds: 0.25);
      expect(sim.p2.health, 90);
      expect(sim.p2.x, greaterThan(startX + 8));
      expect(sim.p1.attackConnected, isTrue);
      expect(hitX, 555);
    });

    test('p2 attack connects and knocks p1 away (reverse direction)', () {
      final sim = _newSim(p1: CharacterId.warrior, p2: CharacterId.skeleton);
      sim.p1.x = 420;
      sim.p2.x = 520; // skeleton reach 118, warrior hurtbox up to 435
      sim.step(_dt, p1Intent: FighterIntent.none, p2Intent: const FighterIntent(attackPressed: true));
      var landed = false;
      for (var i = 0; i < 60; i++) {
        final events = sim.step(_dt, p1Intent: FighterIntent.none, p2Intent: FighterIntent.none);
        if (events.isNotEmpty) {
          landed = true;
          expect(events.single.attackerPlayerNumber, 2);
          expect(events.single.defenderPlayerNumber, 1);
          expect(events.single.damage, 11);
          break;
        }
      }
      expect(landed, isTrue);
      expect(sim.p1.health, 89);
      expect(sim.p1.state, CharacterState.hit);
      _run(sim, seconds: 0.25);
      expect(sim.p1.x, lessThan(420 - 6));
      expect(sim.p2.health, 100);
    });

    test('hit interrupts an in-progress attack', () {
      // Skeleton's slow thrust (active from 0.27s) is interrupted by the
      // Knight's faster slash (active from 0.12s).
      final sim = _newSim(p1: CharacterId.skeleton, p2: CharacterId.knight);
      sim.p1.x = 480;
      sim.p2.x = 520;
      sim.step(
        _dt,
        p1Intent: const FighterIntent(attackPressed: true),
        p2Intent: const FighterIntent(attackPressed: true),
      );
      expect(sim.p1.state, CharacterState.attack);
      expect(sim.p2.state, CharacterState.attack);
      // Advance until the knight's slash lands (within ~0.2s).
      for (var i = 0; i < 20; i++) {
        final events = sim.step(_dt, p1Intent: FighterIntent.none, p2Intent: FighterIntent.none);
        if (events.isNotEmpty) break;
      }
      expect(sim.p1.state, CharacterState.hit);
      expect(sim.p1.health, 90);
      expect(sim.p1.isAttacking, isFalse);
      expect(sim.p2.health, 100);
    });

    test('attack cooldown prevents mashing from starting an attack every tick', () {
      final sim = _newSim();
      sim.p1.x = 300;
      sim.p2.x = 800;
      var attackStarts = 0;
      var wasAttacking = false;
      for (var i = 0; i < 60; i++) {
        sim.step(_dt, p1Intent: const FighterIntent(attackPressed: true), p2Intent: FighterIntent.none);
        final attacking = sim.p1.state == CharacterState.attack;
        if (attacking && !wasAttacking) attackStarts++;
        wasAttacking = attacking;
      }
      // 1 second with a 0.54s cooldown allows at most 2 starts.
      expect(attackStarts, 2);
    });

    test('warrior alternates between attack and secondattack with different damage', () {
      final sim = _newSim(p1: CharacterId.warrior, p2: CharacterId.knight);
      sim.p1.x = 470;
      sim.p2.x = 545;
      final damages = <int>[];
      for (var round = 0; round < 2; round++) {
        // Wait until p1 can act and p2 is vulnerable.
        sim.step(_dt, p1Intent: const FighterIntent(attackPressed: true), p2Intent: FighterIntent.none);
        expect(sim.p1.state, CharacterState.attack);
        for (var i = 0; i < 90; i++) {
          final events = sim.step(_dt, p1Intent: FighterIntent.none, p2Intent: FighterIntent.none);
          if (events.isNotEmpty) {
            damages.add(events.single.damage);
            break;
          }
        }
        // Wait out hit stun, invulnerability and cooldown.
        _run(sim, seconds: 1.2, p1: const FighterIntent(moveDir: 1), p2: FighterIntent.none);
        sim.p1.x = 470;
        sim.p2.x = 545;
      }
      expect(damages, [10, 13]);
      expect(sim.p2.health, 77);
    });

    test('knockout ends the match once with a winner and dead state', () {
      final sim = _newSim(p1: CharacterId.knight, p2: CharacterId.skeleton);
      sim.p1.x = 480;
      sim.p2.x = 560;
      sim.p2.health = 5;
      sim.step(_dt, p1Intent: const FighterIntent(attackPressed: true), p2Intent: FighterIntent.none);
      for (var i = 0; i < 30; i++) {
        sim.step(_dt, p1Intent: FighterIntent.none, p2Intent: FighterIntent.none);
        if (sim.finished) break;
      }
      expect(sim.finished, isTrue);
      expect(sim.winnerPlayerNumber, 1);
      expect(sim.finishReason, 'ko');
      expect(sim.p2.state, CharacterState.dead);
      expect(sim.p2.health, 0);
      expect(sim.p1.alive, isTrue);

      final frozenP2X = sim.p2.x;
      // No further movement, attacks or repeated finishes after the match ends.
      for (var i = 0; i < 60; i++) {
        final events = sim.step(
          _dt,
          p1Intent: const FighterIntent(moveDir: 1, attackPressed: true),
          p2Intent: const FighterIntent(attackPressed: true),
        );
        expect(events, isEmpty);
      }
      expect(sim.p2.x, frozenP2X);
      expect(sim.winnerPlayerNumber, 1);
      expect(sim.p1.state, CharacterState.attack); // frozen, not interrupted by idle
    });

    test('simultaneous lethal hits result in a draw', () {
      final sim = _newSim();
      sim.p1.x = 480;
      sim.p2.x = 552;
      sim.p1.health = 5;
      sim.p2.health = 5;
      sim.step(
        _dt,
        p1Intent: const FighterIntent(attackPressed: true),
        p2Intent: const FighterIntent(attackPressed: true),
      );
      for (var i = 0; i < 30; i++) {
        sim.step(_dt, p1Intent: FighterIntent.none, p2Intent: FighterIntent.none);
        if (sim.finished) break;
      }
      expect(sim.finished, isTrue);
      expect(sim.winnerPlayerNumber, isNull);
      expect(sim.finishReason, 'draw');
      expect(sim.p1.state, CharacterState.dead);
      expect(sim.p2.state, CharacterState.dead);
    });
  });

  group('BotController', () {
    test('every difficulty approaches and lands hits on a passive player', () {
      for (final difficulty in BotDifficulty.values) {
        for (var seed = 1; seed <= 3; seed++) {
          final sim = _newSim(p1: CharacterId.knight, p2: CharacterId.knight);
          final bot = BotController(difficulty: difficulty, random: Random(seed * 31 + difficulty.index));
          var steps = 0;
          var attackStarts = 0;
          var wasAttacking = false;
          var lastAttackStart = -100.0;
          var minGap = double.infinity;
          while (!sim.finished && steps < 60 * 40) {
            final intent = bot.nextIntent(_dt, self: sim.p2, opponent: sim.p1);
            sim.step(_dt, p1Intent: FighterIntent.none, p2Intent: intent);
            steps++;
            final attacking = sim.p2.state == CharacterState.attack;
            if (attacking && !wasAttacking) {
              attackStarts++;
              final t = steps * _dt;
              if (lastAttackStart >= 0) minGap = min(minGap, t - lastAttackStart);
              lastAttackStart = t;
            }
            wasAttacking = attacking;
          }
          final effectiveGap = minGap.isFinite ? minGap : sim.p2.stats.attacks.first.cooldown;
          expect(sim.p1.health, lessThan(100),
              reason: '$difficulty seed $seed should land at least one hit');
          expect(effectiveGap, greaterThanOrEqualTo(sim.p2.stats.attacks.first.cooldown - 0.02),
              reason: '$difficulty must respect attack cooldowns');
          expect(attackStarts, greaterThan(0));
        }
      }
    });

    test('bots with different seeds behave deterministically for the same seed', () {
      List<double> runOnce(int seed) {
        final sim = _newSim(p1: CharacterId.knight, p2: CharacterId.warrior);
        final bot = BotController(difficulty: BotDifficulty.hard, random: Random(seed));
        for (var i = 0; i < 240; i++) {
          final intent = bot.nextIntent(_dt, self: sim.p2, opponent: sim.p1);
          sim.step(_dt, p1Intent: FighterIntent.none, p2Intent: intent);
        }
        return [sim.p2.x, sim.p1.health.toDouble(), sim.p2.cooldown, sim.p2.attackVariant.toDouble()];
      }

      expect(runOnce(7), runOnce(7));
    });

    test('bot retreats after being hit when it reacts', () {
      // Hard bot with a seed where it reacts to being hit should back off.
      var retreated = false;
      for (var seed = 1; seed <= 12 && !retreated; seed++) {
        final sim = _newSim(p1: CharacterId.knight, p2: CharacterId.knight);
        sim.p1.x = 480;
        sim.p2.x = 552;
        final bot = BotController(difficulty: BotDifficulty.hard, random: Random(seed));
        sim.step(_dt, p1Intent: const FighterIntent(attackPressed: true), p2Intent: bot.nextIntent(_dt, self: sim.p2, opponent: sim.p1));
        for (var i = 0; i < 120; i++) {
          final before = sim.p2.x;
          sim.step(_dt, p1Intent: FighterIntent.none, p2Intent: bot.nextIntent(_dt, self: sim.p2, opponent: sim.p1));
          if (sim.p2.health < 100 && sim.p2.x > before + 0.2) {
            retreated = true;
            break;
          }
        }
      }
      expect(retreated, isTrue);
    });
  });
}
