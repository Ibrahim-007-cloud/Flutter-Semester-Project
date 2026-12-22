import '../../data/character_definitions.dart';
import 'arena_spec.dart';
import 'combat_system.dart';
import 'fighter_actor.dart';
import 'fighter_intent.dart';

enum FighterSlot {
  p1,
  p2;
}

/// Complete authoritative match simulation used offline (player vs bot) and
/// on the online host (player 1 = host, player 2 = guest input).
class MatchSimulation {
  MatchSimulation({
    required this.arena,
    required this.p1,
    required this.p2,
  }) : combat = CombatSystem(arena);

  factory MatchSimulation.forArena({
    required ArenaSpec arena,
    required CharacterId p1Character,
    required CharacterId p2Character,
  }) {
    return MatchSimulation(
      arena: arena,
      p1: FighterActor(
        playerNumber: 1,
        definition: characterDefinition(p1Character),
        arena: arena,
        spawnX: arena.spawnP1X,
        facing: 1,
      ),
      p2: FighterActor(
        playerNumber: 2,
        definition: characterDefinition(p2Character),
        arena: arena,
        spawnX: arena.spawnP2X,
        facing: -1,
      ),
    );
  }

  final ArenaSpec arena;
  final FighterActor p1;
  final FighterActor p2;
  final CombatSystem combat;

  /// Set to true when the countdown finishes and combat may begin.
  bool started = false;

  /// True once a fighter has died; the match ends exactly once.
  bool finished = false;

  /// 1 or 2 for a knockout, null for a draw. Only meaningful when [finished].
  int? winnerPlayerNumber;

  /// `ko` or `draw`.
  String? finishReason;

  double elapsed = 0;
  int tick = 0;

  FighterActor? fighterByNumber(int? number) {
    if (number == 1) return p1;
    if (number == 2) return p2;
    return null;
  }

  FighterActor? opponentOf(FighterActor fighter) {
    if (identical(fighter, p1)) return p2;
    if (identical(fighter, p2)) return p1;
    return null;
  }

  /// Advances the whole match by one tick and returns the hits that landed.
  List<HitEvent> step(
    double dt, {
    required FighterIntent p1Intent,
    required FighterIntent p2Intent,
  }) {
    if (!started || finished || dt <= 0) return const [];

    // Guard against huge frame gaps (tab switch, lag spike).
    final stepDt = dt > 1 / 30 ? 1 / 30 : dt;
    elapsed += stepDt;

    p1.update(stepDt, intent: p1Intent, opponentX: p2.x);
    p2.update(stepDt, intent: p2Intent, opponentX: p1.x);

    _separateFighters();
    final events = combat.resolve(p1, p2);

    final p1Dead = !p1.alive;
    final p2Dead = !p2.alive;
    if (p1Dead || p2Dead) {
      finished = true;
      if (p1Dead && p2Dead) {
        winnerPlayerNumber = null;
        finishReason = 'draw';
      } else if (p1Dead) {
        winnerPlayerNumber = 2;
        finishReason = 'ko';
      } else {
        winnerPlayerNumber = 1;
        finishReason = 'ko';
      }
      // Freeze both fighters so no movement continues after the knockout.
      p1.vx = 0;
      p1.knockbackVx = 0;
      p2.vx = 0;
      p2.knockbackVx = 0;
    }

    tick++;
    return events;
  }

  /// Ends the round outside of normal hit detection (forfeit, disconnect).
  ///
  /// [winnerPlayerNumber] is 1 or 2, or null for a double knockout. Losing
  /// fighters are put straight into the dead state so the knockout animation
  /// and the regular result overlay still play.
  void forceFinish({required int? winnerPlayerNumber, required String reason}) {
    if (finished) return;
    finished = true;
    this.winnerPlayerNumber = winnerPlayerNumber;
    finishReason = reason;
    if (winnerPlayerNumber == 1) {
      p2.forceKnockout();
    } else if (winnerPlayerNumber == 2) {
      p1.forceKnockout();
    } else {
      p1.forceKnockout();
      p2.forceKnockout();
    }
    p1.vx = 0;
    p2.vx = 0;
    p1.knockbackVx = 0;
    p2.knockbackVx = 0;
  }

  /// Keeps the fighters from walking through each other.
  void _separateFighters() {
    if (!p1.alive || !p2.alive) return;
    final s = arena.scale;
    final minSeparation = (p1.stats.halfWidth + p2.stats.halfWidth) * s * 0.9;

    // A few passes so a fighter pinned against the arena edge still blocks the
    // other one instead of letting them overlap.
    for (var pass = 0; pass < 4; pass++) {
      var dx = p2.x - p1.x;
      if (dx.abs() >= minSeparation) break;
      if (dx == 0) dx = 0.0001;
      final dir = dx > 0 ? 1.0 : -1.0;
      final overlap = minSeparation - dx.abs();
      p1.x -= dir * overlap * 0.5;
      p2.x += dir * overlap * 0.5;
      _clampX(p1);
      _clampX(p2);
    }
  }

  void _clampX(FighterActor fighter) {
    final halfWidth = fighter.stats.halfWidth * arena.scale;
    fighter.x = fighter.x.clamp(arena.minX + halfWidth, arena.maxX - halfWidth);
  }

  MatchSnapshot toSnapshot({int? sequence}) => MatchSnapshot(
        round: round,
        seq: sequence ?? tick,
        time: elapsed,
        p1: p1.toSnapshot(),
        p2: p2.toSnapshot(),
        finished: finished,
        winnerPlayerNumber: winnerPlayerNumber,
        finishReason: finishReason,
      );

  int round = 1;
}

/// Serializable host-authoritative snapshot published to the online guest.
class MatchSnapshot {
  const MatchSnapshot({
    required this.round,
    required this.seq,
    required this.time,
    required this.p1,
    required this.p2,
    required this.finished,
    required this.winnerPlayerNumber,
    required this.finishReason,
  });

  final int round;
  final int seq;
  final double time;
  final FighterSnapshot p1;
  final FighterSnapshot p2;
  final bool finished;
  final int? winnerPlayerNumber;
  final String? finishReason;

  Map<String, dynamic> toMap() => {
        'round': round,
        'seq': seq,
        't': time,
        'p1': p1.toMap(),
        'p2': p2.toMap(),
        'fin': finished,
        'w': winnerPlayerNumber,
        'reason': finishReason,
      };

  static MatchSnapshot? fromMap(Map<String, dynamic>? map) {
    if (map == null) return null;
    final p1Map = map['p1'];
    final p2Map = map['p2'];
    if (p1Map is! Map || p2Map is! Map) return null;
    final winnerRaw = map['w'];
    return MatchSnapshot(
      round: (map['round'] as num?)?.toInt() ?? 1,
      seq: (map['seq'] as num?)?.toInt() ?? 0,
      time: (map['t'] as num?)?.toDouble() ?? 0,
      p1: FighterSnapshot.fromMap(Map<String, dynamic>.from(p1Map)),
      p2: FighterSnapshot.fromMap(Map<String, dynamic>.from(p2Map)),
      finished: map['fin'] as bool? ?? false,
      winnerPlayerNumber: winnerRaw is num ? winnerRaw.toInt() : null,
      finishReason: map['reason']?.toString(),
    );
  }
}
