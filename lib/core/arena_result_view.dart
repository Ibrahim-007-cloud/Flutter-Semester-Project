import 'package:material_ui/material_ui.dart';

import '../game/rendering/arena_game.dart';
import 'app_theme.dart';

/// Text/colour summary of how a round ended, from the local player's view.
class ArenaResultView {
  const ArenaResultView({
    required this.title,
    required this.subtitle,
    required this.color,
    required this.glyph,
    required this.isWin,
    required this.isDraw,
    required this.isForfeit,
  });

  final String title;
  final String subtitle;
  final Color color;
  final String glyph;
  final bool isWin;
  final bool isDraw;

  /// True when the round ended because an opponent left or disconnected.
  final bool isForfeit;
}

/// Describes the finished round in [state] for the result overlay.
///
/// [opponentName] is the display name of the other fighter as shown on the
/// HUD. A forfeit usually awards the win to the local player; if the local
/// player left (or was disconnected) it is described as a forfeit loss.
ArenaResultView describeArenaResult(
  ArenaHudState state, {
  required String opponentName,
}) {
  final local = state.localPlayerNumber;
  final reason = state.finishReason;
  final isForfeit = reason == 'opponent_left' || reason == 'opponent_disconnected';
  final isDraw = reason == 'draw' || state.winnerPlayerNumber == null;
  final localWon = !isDraw && state.winnerPlayerNumber == local;

  if (isDraw) {
    return const ArenaResultView(
      title: 'DRAW',
      subtitle: 'Double knockout — neither fighter is left standing.',
      color: AppColors.sky,
      glyph: '=',
      isWin: false,
      isDraw: true,
      isForfeit: false,
    );
  }

  if (localWon) {
    final String subtitle;
    if (reason == 'opponent_left') {
      subtitle = '$opponentName left the match. You win by forfeit.';
    } else if (reason == 'opponent_disconnected') {
      subtitle = '$opponentName disconnected. You win by forfeit.';
    } else {
      subtitle = 'K.O.! $opponentName is down.';
    }
    return ArenaResultView(
      title: 'VICTORY',
      subtitle: subtitle,
      color: AppColors.gold,
      glyph: '*',
      isWin: true,
      isDraw: false,
      isForfeit: isForfeit,
    );
  }

  final String subtitle;
  if (reason == 'opponent_left' || reason == 'opponent_disconnected') {
    subtitle = '$opponentName wins the round by forfeit.';
  } else {
    subtitle = 'K.O. — $opponentName wins the round.';
  }
  return ArenaResultView(
    title: 'DEFEAT',
    subtitle: subtitle,
    color: AppColors.crimson,
    glyph: 'X',
    isWin: false,
    isDraw: false,
    isForfeit: isForfeit,
  );
}
