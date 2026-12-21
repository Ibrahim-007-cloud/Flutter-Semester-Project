import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_theme.dart';
import '../core/error_text.dart';
import '../core/formatters.dart';
import '../core/pixel_ui.dart';
import '../data/character_definitions.dart';
import '../models/matchmaking_models.dart';
import '../models/online_match.dart';
import '../services/matchmaking_service.dart';
import '../services/online_match_service.dart';
import '../widgets/character_preview.dart';
import 'online_game_screen.dart';

/// Random-opponent matchmaking for online play.
///
/// The screen keeps a `matchmaking/{uid}` queue entry fresh while it is open.
/// Either player's client may pair the two entries inside a transaction; the
/// queue stream then delivers the new `matchId`, and this screen opens the
/// [OnlineGameScreen]. There are no friend lists, rooms or invite codes.
class MatchmakingScreen extends StatefulWidget {
  const MatchmakingScreen({
    super.key,
    required this.uid,
    required this.username,
    required this.characterId,
    this.matchmakingService,
    this.onlineMatchService,
  });

  final String uid;
  final String username;
  final CharacterId characterId;
  final MatchmakingService? matchmakingService;
  final OnlineMatchService? onlineMatchService;

  @override
  State<MatchmakingScreen> createState() => _MatchmakingScreenState();
}

class _MatchmakingScreenState extends State<MatchmakingScreen> {
  late final MatchmakingService _queue =
      widget.matchmakingService ?? MatchmakingService();
  late final OnlineMatchService _matches =
      widget.onlineMatchService ?? OnlineMatchService();

  StreamSubscription<QueueEntry?>? _queueSub;
  Timer? _ticker;

  Duration _elapsed = Duration.zero;
  int _tick = 0;
  bool _enqueued = false;
  bool _starting = false;
  bool _matching = false;
  bool _navigating = false;
  bool _leaving = false;
  String? _error;
  String? _fatalError;
  String? _pendingMatchId;

  @override
  void initState() {
    super.initState();
    unawaited(_start(initial: true));
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _queueSub?.cancel();
    // Leaving this screen for any reason (cancel, back, or after the match
    // ended) removes our own queue entry. Deleting an already consumed entry
    // is a harmless no-op.
    unawaited(_queue.cancel(widget.uid));
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Queue lifecycle
  // ---------------------------------------------------------------------------

  Future<void> _start({bool initial = false}) async {
    if (_starting || _leaving) return;
    _starting = true;
    _error = null;
    _fatalError = null;
    _pendingMatchId = null;
    _ticker?.cancel();
    _queueSub?.cancel();
    _enqueued = false;
    _elapsed = Duration.zero;
    _tick = 0;
    if (!initial) {
      setState(() {});
    }

    try {
      await _queue.enqueue(
        uid: widget.uid,
        username: widget.username,
        characterId: widget.characterId,
      );
    } catch (error) {
      if (!mounted || _leaving) return;
      setState(() {
        _starting = false;
        _error = describeFirestoreError(error);
      });
      return;
    }
    if (_leaving) {
      // The search was cancelled while the enqueue write was still in flight.
      // Remove the late entry so nobody can be matched with a player who has
      // already left this screen.
      unawaited(_queue.cancel(widget.uid));
      return;
    }
    if (!mounted) return;

    setState(() {
      _starting = false;
      _enqueued = true;
    });
    _queueSub = _queue.watchQueue(widget.uid).listen(
      _onQueue,
      onError: (Object error) {
        if (!mounted) return;
        setState(() => _error = describeFirestoreError(error));
      },
    );
    _ticker = Timer.periodic(const Duration(seconds: 1), _onTick);
    // First pairing attempt shortly after entering the queue.
    Timer(const Duration(milliseconds: 450), () {
      if (mounted) unawaited(_tryMatch());
    });
  }

  void _onTick(Timer timer) {
    if (!mounted || _leaving) return;
    setState(() {
      _tick++;
      _elapsed += const Duration(seconds: 1);
    });
    if (_tick % 8 == 0) unawaited(_refresh());
    if (_tick % 3 == 0) unawaited(_tryMatch());
  }

  Future<void> _refresh() async {
    if (!_enqueued || _navigating || _leaving) return;
    try {
      await _queue.refresh(uid: widget.uid);
    } catch (_) {
      // The next tick tries again; a transient failure just means our entry
      // may be ignored by other players for a moment.
    }
  }

  Future<void> _tryMatch() async {
    if (_matching || _navigating || _leaving || !_enqueued) return;
    _matching = true;
    try {
      final matchId = await _queue.tryMatch(
        uid: widget.uid,
        username: widget.username,
        characterId: widget.characterId,
      );
      // Cancelling while the transaction was in flight wins: do not open a
      // match after the player has already left the queue.
      if (matchId != null && mounted && !_leaving) {
        await _openMatch(matchId);
      }
    } catch (error) {
      if (mounted && !_navigating && !_leaving) {
        setState(() => _error = describeFirestoreError(error));
      }
    } finally {
      _matching = false;
    }
  }

  void _onQueue(QueueEntry? entry) {
    if (!mounted || _navigating || _leaving || entry == null) return;
    final matchId = entry.matchId;
    if (entry.isMatched && matchId != null && matchId.isNotEmpty) {
      unawaited(_openMatch(matchId));
    }
  }

  Future<void> _openMatch(String matchId) async {
    if (_navigating || _leaving) return;
    _navigating = true;
    _pendingMatchId = matchId;
    _ticker?.cancel();
    if (mounted) {
      setState(() {
        _error = null;
        _fatalError = null;
      });
    }

    OnlineMatch? match;
    String? loadError;
    for (var attempt = 0; attempt < 3 && match == null; attempt++) {
      try {
        match = await _matches.fetchMatch(matchId);
      } catch (error) {
        loadError = describeFirestoreError(error);
        // A permission or configuration error will not fix itself on retry.
        if (error is FirebaseException && error.code == 'permission-denied') {
          break;
        }
      }
      if (match == null) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
    }
    // The player may have pressed back while the match document was loading.
    if (!mounted || _leaving) return;

    if (match == null) {
      setState(() {
        _navigating = false;
        _fatalError = loadError ?? 'The match document could not be found.';
      });
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OnlineGameScreen(
          match: match!,
          localUid: widget.uid,
          matchService: _matches,
        ),
      ),
    );
    // OnlineGameScreen normally returns straight to the root route. If it was
    // dismissed in any other way, make sure this screen is not left behind.
    if (mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  void _retryOpenMatch() {
    final matchId = _pendingMatchId;
    if (matchId == null || _navigating || _leaving) return;
    setState(() => _fatalError = null);
    unawaited(_openMatch(matchId));
  }

  Future<void> _cancelSearch() async {
    if (_leaving) return;
    _leaving = true;
    _ticker?.cancel();
    _queueSub?.cancel();
    try {
      await _queue.cancel(widget.uid);
    } catch (_) {
      // Stale queue entries expire on their own after 45 seconds.
    }
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final definition = characterDefinition(widget.characterId);
    final searching = _enqueued && !_navigating && _fatalError == null;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        unawaited(_cancelSearch());
      },
      child: Scaffold(
        body: ArenaBackdrop(
          image: 'assets/images/background_2.png',
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 16, 8),
                  child: Row(
                    children: [
                      PixelButton(
                        label: 'BACK',
                        icon: Icons.arrow_back_rounded,
                        compact: true,
                        onPressed:
                            _leaving ? null : () => unawaited(_cancelSearch()),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'ONLINE MATCHMAKING',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.6,
                                color: AppColors.text,
                                fontFamilyFallback: AppColors.pixelFontFallback,
                              ),
                            ),
                            Text(
                              'Random opponent · same stage for both fighters',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: AppColors.muted, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: _fatalError != null
                            ? _FatalPanel(
                                message: _fatalError!,
                                onRetry: _pendingMatchId == null
                                    ? null
                                    : _retryOpenMatch,
                                onMenu: () =>
                                    unawaited(_cancelSearch()),
                              )
                            : PixelPanel(
                                borderColor: definition.accentColor.withValues(alpha: 0.8),
                                padding: const EdgeInsets.all(18),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    if (_navigating)
                                      const _FoundBanner()
                                    else if (searching)
                                      _SearchingBanner(elapsed: _elapsed)
                                    else
                                      const _PreparingBanner(),
                                    const SizedBox(height: 16),
                                    Center(
                                      child: SizedBox(
                                        width: 210,
                                        child: CharacterPreview(
                                          characterId: widget.characterId,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      '${definition.displayName.toUpperCase()}  ·  ${widget.username.toUpperCase()}',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 1.6,
                                        color: definition.accentColor,
                                        fontFamilyFallback: AppColors.pixelFontFallback,
                                        shadows: const [
                                          Shadow(color: Colors.black, offset: Offset(2, 2)),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    const Text(
                                      'You are fighting with your selected fighter on a random stage '
                                      'chosen when the match is made. The first player in the queue hosts the '
                                      'arena and keeps both fighters in sync.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.45),
                                    ),
                                    const SizedBox(height: 16),
                                    if (_error != null) ..._buildErrorBox(),
                                    if (searching) ...[
                                      const SizedBox(height: 4),
                                      PixelButton(
                                        label: 'CANCEL SEARCH',
                                        icon: Icons.close_rounded,
                                        style: PixelButtonStyle.danger,
                                        expand: true,
                                        onPressed: () => unawaited(_cancelSearch()),
                                      ),
                                    ] else if (!_navigating) ...[
                                      const SizedBox(height: 4),
                                      PixelButton(
                                        label: 'BACK TO MENU',
                                        icon: Icons.home_rounded,
                                        style: PixelButtonStyle.secondary,
                                        expand: true,
                                        onPressed: () => Navigator.of(context).pop(),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildErrorBox() {
    return [
      Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: AppColors.crimson.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: AppColors.crimson.withValues(alpha: 0.65), width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.wifi_tethering_error_rounded, color: AppColors.crimson, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _error!,
                    style: const TextStyle(color: Color(0xFFFFC2C2), fontSize: 12.5, height: 1.35),
                  ),
                ),
              ],
            ),
            if (!_navigating) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: PixelButton(
                  label: _enqueued ? 'RESTART SEARCH' : 'TRY AGAIN',
                  icon: Icons.refresh_rounded,
                  compact: true,
                  onPressed: () => unawaited(_start()),
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
    ];
  }
}

class _SearchingBanner extends StatelessWidget {
  const _SearchingBanner({required this.elapsed});

  final Duration elapsed;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2.6),
            ),
            SizedBox(width: 10),
            Text(
              'SEARCHING FOR AN OPPONENT',
              style: TextStyle(
                color: AppColors.gold,
                fontSize: 14,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.3,
                fontFamilyFallback: AppColors.pixelFontFallback,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Time in queue  ${formatElapsed(elapsed)}',
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
            fontFamilyFallback: AppColors.pixelFontFallback,
          ),
        ),
      ],
    );
  }
}

class _PreparingBanner extends StatelessWidget {
  const _PreparingBanner();

  @override
  Widget build(BuildContext context) {
    return const Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2.6),
        ),
        SizedBox(width: 10),
        Text(
          'ENTERING THE QUEUE…',
          style: TextStyle(
            color: AppColors.gold,
            fontSize: 14,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.3,
            fontFamilyFallback: AppColors.pixelFontFallback,
          ),
        ),
      ],
    );
  }
}

class _FoundBanner extends StatelessWidget {
  const _FoundBanner();

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: [
        Text(
          'OPPONENT FOUND!',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.emerald,
            fontSize: 22,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.2,
            fontFamilyFallback: AppColors.pixelFontFallback,
            shadows: [Shadow(color: Colors.black, offset: Offset(2, 2))],
          ),
        ),
        SizedBox(height: 6),
        Text(
          'Loading the arena…',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted, fontSize: 12.5),
        ),
      ],
    );
  }
}

class _FatalPanel extends StatelessWidget {
  const _FatalPanel({
    required this.message,
    required this.onMenu,
    this.onRetry,
  });

  final String message;
  final VoidCallback onMenu;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return PixelPanel(
      borderColor: AppColors.crimson,
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.error_outline_rounded, color: AppColors.crimson, size: 38),
          const SizedBox(height: 10),
          const Text(
            'MATCH COULD NOT BE OPENED',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 1.4),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted, height: 1.45, fontSize: 13),
          ),
          const SizedBox(height: 16),
          if (onRetry != null) ...[
            PixelButton(
              label: 'TRY AGAIN',
              icon: Icons.refresh_rounded,
              style: PixelButtonStyle.primary,
              expand: true,
              onPressed: onRetry,
            ),
            const SizedBox(height: 8),
          ],
          PixelButton(
            label: 'BACK TO MENU',
            icon: Icons.home_rounded,
            style: PixelButtonStyle.secondary,
            expand: true,
            onPressed: onMenu,
          ),
        ],
      ),
    );
  }
}
