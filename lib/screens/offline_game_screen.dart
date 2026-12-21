import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_theme.dart';
import '../core/arena_result_view.dart';
import '../core/error_text.dart';
import '../core/pixel_ui.dart';
import '../data/character_definitions.dart';
import '../data/level_definitions.dart';
import '../game/input/player_input.dart';
import '../game/rendering/arena_game.dart';
import '../game/simulation/bot_controller.dart';
import '../services/stats_service.dart';
import '../widgets/match_hud.dart';

/// Everything chosen on the offline setup screen for one local match.
class OfflineMatchConfig {
  const OfflineMatchConfig({
    required this.uid,
    required this.username,
    required this.playerCharacter,
    required this.opponentCharacter,
    required this.level,
    required this.difficulty,
  });

  final String uid;
  final String username;
  final CharacterId playerCharacter;
  final CharacterId opponentCharacter;
  final LevelDefinition level;
  final BotDifficulty difficulty;
}

enum _ReportStatus { idle, sending, saved, failed }

/// Offline arena: local player (P1) versus the CPU bot (P2).
///
/// Shows the health bars, countdown, touch controls and pause menu, and
/// records every finished round as an offline match report that the trusted
/// backend applies to the profile stats.
class OfflineGameScreen extends StatefulWidget {
  const OfflineGameScreen({
    super.key,
    required this.config,
    this.statsService,
  });

  final OfflineMatchConfig config;
  final StatsService? statsService;

  @override
  State<OfflineGameScreen> createState() => _OfflineGameScreenState();
}

class _OfflineGameScreenState extends State<OfflineGameScreen> {
  late final FighterInputState _input = FighterInputState();
  late final ArenaGame _arena;
  late final StatsService _stats;
  late final String _sessionId;
  final FocusNode _focusNode = FocusNode(debugLabel: 'offline-arena');

  _ReportStatus _reportStatus = _ReportStatus.idle;
  String? _reportError;
  OfflineReport? _pendingReport;
  int _reportToken = 0;

  @override
  void initState() {
    super.initState();
    _stats = widget.statsService ?? StatsService();
    _sessionId = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final config = widget.config;
    final opponent = characterDefinition(config.opponentCharacter);
    _arena = ArenaGame(
      config: ArenaConfig(
        mode: ArenaMode.offline,
        level: config.level,
        p1Character: config.playerCharacter,
        p2Character: config.opponentCharacter,
        p1Name: config.username,
        p2Name: '${opponent.displayName} ${config.difficulty.label}',
        startingRound: 1,
        difficulty: config.difficulty,
      ),
      input: _input,
    );
    _arena.onRoundFinished = _handleRoundFinished;
  }

  @override
  void dispose() {
    _arena.onRoundFinished = null;
    _reportToken++;
    _input.clearHeld();
    _focusNode.dispose();
    super.dispose();
  }

  bool get _usesTouchControls {
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.fuchsia;
  }

  void _refocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _focusNode.canRequestFocus) {
        _focusNode.requestFocus();
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Input, pause, navigation
  // ---------------------------------------------------------------------------

  KeyEventResult _onKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.keyP) {
      _togglePause();
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      _handleBack();
      return KeyEventResult.handled;
    }
    if (_arena.isPaused) return KeyEventResult.ignored;
    return _input.handleKeyEvent(event)
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  void _togglePause() {
    final state = _arena.hud.value;
    if (state.resultVisible || state.errorMessage != null) return;
    if (_arena.isPaused) {
      _arena.setPaused(false);
      _input.clearHeld();
      _refocus();
    } else {
      _input.clearHeld();
      _arena.setPaused(true);
    }
  }

  void _handleBack() {
    final state = _arena.hud.value;
    if (state.errorMessage != null || state.resultVisible) {
      _exitToMenu();
      return;
    }
    if (_arena.isPaused) {
      _exitToMenu();
    } else {
      _togglePause();
    }
  }

  void _exitToMenu() {
    _input.clearHeld();
    _reportToken++;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  // ---------------------------------------------------------------------------
  // Result reporting (trusted backend applies the stats)
  // ---------------------------------------------------------------------------

  void _handleRoundFinished(ArenaResult result) {
    final config = widget.config;
    final outcome = result.finishReason == 'draw'
        ? 'draw'
        : (result.winnerPlayerNumber == 1 ? 'win' : 'loss');
    final report = OfflineReport(
      reportId: '${config.uid}_${_sessionId}_r${result.round}',
      uid: config.uid,
      result: outcome,
      difficulty: config.difficulty.name,
      playerCharacter: config.playerCharacter,
      opponentCharacter: config.opponentCharacter,
      levelId: config.level.id,
    );
    _pendingReport = report;
    unawaited(_submitReport(report));
  }

  Future<void> _submitReport(OfflineReport report) async {
    final token = ++_reportToken;
    if (mounted) {
      setState(() {
        _reportStatus = _ReportStatus.sending;
        _reportError = null;
      });
    }
    try {
      await _stats.submitOfflineResult(report);
      if (!mounted || token != _reportToken) return;
      setState(() => _reportStatus = _ReportStatus.saved);
    } catch (error) {
      if (!mounted || token != _reportToken) return;
      setState(() {
        _reportStatus = _ReportStatus.failed;
        _reportError = describeFirestoreError(error);
      });
    }
  }

  void _retryReport() {
    final report = _pendingReport;
    if (report == null || _reportStatus == _ReportStatus.sending) return;
    unawaited(_submitReport(report));
  }

  void _rematch() {
    // Invalidate any in-flight report callback from the previous round.
    _reportToken++;
    _input.clearHeld();
    setState(() {
      _reportStatus = _ReportStatus.idle;
      _reportError = null;
      _pendingReport = null;
    });
    _arena.restartOfflineRound();
    _refocus();
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  Widget _buildReportStatus() {
    switch (_reportStatus) {
      case _ReportStatus.idle:
        return const SizedBox.shrink();
      case _ReportStatus.sending:
        return const Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 13,
              height: 13,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 8),
            Flexible(
              child: Text(
                'Recording result with the server…',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ),
          ],
        );
      case _ReportStatus.saved:
        return const Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.check_circle_rounded, color: AppColors.emerald, size: 16),
            SizedBox(width: 6),
            Flexible(
              child: Text(
                'Result recorded. Profile stats update within a few seconds.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.emerald, fontSize: 12, height: 1.35),
              ),
            ),
          ],
        );
      case _ReportStatus.failed:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.cloud_off_rounded, color: AppColors.crimson, size: 16),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'Result not recorded yet: ${_reportError ?? 'network error'}',
                    style: const TextStyle(color: AppColors.crimson, fontSize: 12, height: 1.35),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            PixelButton(
              label: 'RETRY SAVE',
              icon: Icons.refresh_rounded,
              style: PixelButtonStyle.secondary,
              compact: true,
              onPressed: _retryReport,
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final showTouch = _usesTouchControls;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBack();
      },
      child: Scaffold(
        backgroundColor: AppColors.bgDeep,
        body: KeyboardListener(
          focusNode: _focusNode,
          autofocus: true,
          onKeyEvent: _onKeyEvent,
          child: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _focusNode.requestFocus,
                child: GameWidget<ArenaGame>(
                  game: _arena,
                  loadingBuilder: (context) => const ColoredBox(
                    color: Color(0xFF07060D),
                    child: PixelLoading(message: 'LOADING ARENA'),
                  ),
                  errorBuilder: (context, error) => const ColoredBox(
                    color: Color(0xFF07060D),
                    child: PixelLoading(message: 'ARENA FAILED TO LOAD'),
                  ),
                ),
              ),
              ValueListenableBuilder<ArenaHudState>(
                valueListenable: _arena.hud,
                builder: (context, state, _) {
                  final resultView = state.resultVisible
                      ? describeArenaResult(state, opponentName: state.p2Name)
                      : null;
                  final showTouchNow = showTouch &&
                      !state.paused &&
                      !state.resultVisible &&
                      state.errorMessage == null &&
                      state.countdownSeconds == null;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: SafeArea(
                          bottom: false,
                          child: MatchHud(
                            state: state,
                            onPause: _togglePause,
                            pauseEnabled: !state.resultVisible &&
                                state.errorMessage == null,
                          ),
                        ),
                      ),
                      if (showTouchNow)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: TouchControls(input: _input),
                        ),
                      if (!state.paused && state.countdownSeconds != null)
                        CountdownBanner(seconds: state.countdownSeconds!),
                      if (!state.paused && state.fightBanner)
                        const FightBanner(),
                      if (state.errorMessage != null)
                        ArenaMessageOverlay(
                          title: 'ARENA ERROR',
                          subtitle: state.errorMessage,
                          titleColor: AppColors.crimson,
                          icon: '!',
                          actions: [
                            PixelButton(
                              label: 'MAIN MENU',
                              icon: Icons.home_rounded,
                              style: PixelButtonStyle.primary,
                              onPressed: _exitToMenu,
                            ),
                          ],
                        )
                      else if (state.paused)
                        ArenaMessageOverlay(
                          title: 'PAUSED',
                          subtitle:
                              'The fight is frozen. Resume when you are ready, or leave to the main menu.',
                          icon: 'II',
                          titleColor: AppColors.sky,
                          actions: [
                            PixelButton(
                              label: 'RESUME',
                              icon: Icons.play_arrow_rounded,
                              style: PixelButtonStyle.primary,
                              onPressed: _togglePause,
                            ),
                            PixelButton(
                              label: 'MAIN MENU',
                              icon: Icons.home_rounded,
                              style: PixelButtonStyle.danger,
                              onPressed: _exitToMenu,
                            ),
                          ],
                        )
                      else if (resultView != null)
                        ArenaMessageOverlay(
                          title: resultView.title,
                          subtitle: resultView.subtitle,
                          titleColor: resultView.color,
                          icon: resultView.glyph,
                          footer: _buildReportStatus(),
                          actions: [
                            PixelButton(
                              label: 'REMATCH',
                              icon: Icons.replay_rounded,
                              style: PixelButtonStyle.primary,
                              onPressed: _rematch,
                            ),
                            PixelButton(
                              label: 'MAIN MENU',
                              icon: Icons.home_rounded,
                              style: PixelButtonStyle.secondary,
                              onPressed: _exitToMenu,
                            ),
                          ],
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
