import 'package:material_ui/material_ui.dart';

import '../core/app_theme.dart';
import '../core/formatters.dart';
import '../core/pixel_ui.dart';
import '../data/character_definitions.dart';
import '../game/input/player_input.dart';
import '../game/rendering/arena_game.dart';

/// Top-of-screen fighting HUD: two health bars, names, round and timer.
class MatchHud extends StatelessWidget {
  const MatchHud({
    super.key,
    required this.state,
    this.onPause,
    this.pauseEnabled = true,
  });

  final ArenaHudState state;
  final VoidCallback? onPause;
  final bool pauseEnabled;

  @override
  Widget build(BuildContext context) {
    final p1Accent = characterDefinition(state.p1Character).accentColor;
    final p2Accent = characterDefinition(state.p2Character).accentColor;

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _FighterBar(
              name: state.p1Name,
              character: state.p1Character,
              health: state.p1Health,
              maxHealth: state.p1MaxHealth,
              accent: p1Accent,
              alignRight: false,
              sideLabel: state.localPlayerNumber == 1 ? 'YOU' : 'P1',
            ),
          ),
          const SizedBox(width: 8),
          _CenterClock(state: state, onPause: onPause, pauseEnabled: pauseEnabled),
          const SizedBox(width: 8),
          Expanded(
            child: _FighterBar(
              name: state.p2Name,
              character: state.p2Character,
              health: state.p2Health,
              maxHealth: state.p2MaxHealth,
              accent: p2Accent,
              alignRight: true,
              sideLabel: state.localPlayerNumber == 2 ? 'YOU' : 'P2',
            ),
          ),
        ],
      ),
    );
  }
}

class _CenterClock extends StatelessWidget {
  const _CenterClock({
    required this.state,
    this.onPause,
    required this.pauseEnabled,
  });

  final ArenaHudState state;
  final VoidCallback? onPause;
  final bool pauseEnabled;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 92),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.bgDeep.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.border, width: 2),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'ROUND ${state.round}',
            style: const TextStyle(
              color: AppColors.gold,
              fontSize: 10,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.3,
              fontFamilyFallback: AppColors.pixelFontFallback,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            formatClock(state.elapsedSeconds),
            style: const TextStyle(
              color: AppColors.text,
              fontSize: 20,
              height: 1.1,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.2,
              fontFamilyFallback: AppColors.pixelFontFallback,
            ),
          ),
          if (pauseEnabled && onPause != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: InkWell(
                onTap: onPause,
                borderRadius: BorderRadius.circular(3),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Icon(
                    state.paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                    size: 18,
                    color: AppColors.muted,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FighterBar extends StatelessWidget {
  const _FighterBar({
    required this.name,
    required this.character,
    required this.health,
    required this.maxHealth,
    required this.accent,
    required this.alignRight,
    required this.sideLabel,
  });

  final String name;
  final CharacterId character;
  final int health;
  final int maxHealth;
  final Color accent;
  final bool alignRight;
  final String sideLabel;

  @override
  Widget build(BuildContext context) {
    final fraction = maxHealth <= 0 ? 0.0 : (health / maxHealth).clamp(0.0, 1.0);
    final hpColor = fraction > 0.5
        ? AppColors.hpGreen
        : fraction > 0.25
            ? AppColors.hpAmber
            : AppColors.hpRed;

    return Column(
      crossAxisAlignment:
          alignRight ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment:
              alignRight ? MainAxisAlignment.end : MainAxisAlignment.start,
          children: [
            if (!alignRight) ...[
              PixelTag(sideLabel, color: accent),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                name.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.0,
                  fontFamilyFallback: AppColors.pixelFontFallback,
                  shadows: [
                    Shadow(color: Colors.black, offset: Offset(1, 1)),
                  ],
                ),
              ),
            ),
            if (alignRight) ...[
              const SizedBox(width: 6),
              PixelTag(sideLabel, color: accent),
            ],
          ],
        ),
        const SizedBox(height: 5),
        Container(
          height: 18,
          decoration: BoxDecoration(
            color: AppColors.bgDeep.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: accent.withValues(alpha: 0.85), width: 2),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(1.5),
            child: Stack(
              fit: StackFit.expand,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: fraction),
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  builder: (context, value, _) {
                    return Align(
                      alignment:
                          alignRight ? Alignment.centerRight : Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: value,
                        heightFactor: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: hpColor,
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Color.lerp(hpColor, Colors.white, 0.35)!,
                                hpColor,
                                Color.lerp(hpColor, Colors.black, 0.22)!,
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                // Ten hard segment dividers keep the pixel/arcade look.
                Row(
                  children: List.generate(
                    9,
                    (_) => Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Container(
                          width: 1.5,
                          color: AppColors.bgDeep.withValues(alpha: 0.65),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          '$health / $maxHealth HP',
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
            fontFamilyFallback: AppColors.pixelFontFallback,
          ),
        ),
      ],
    );
  }
}

/// Big 3-2-1 countdown drawn over the arena.
class CountdownBanner extends StatelessWidget {
  const CountdownBanner({super.key, required this.seconds});

  final int seconds;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Center(
        child: Text(
          '$seconds',
          style: const TextStyle(
            fontSize: 120,
            height: 1.0,
            fontWeight: FontWeight.w900,
            color: AppColors.gold,
            fontFamilyFallback: AppColors.pixelFontFallback,
            shadows: [
              Shadow(color: AppColors.crimson, offset: Offset(6, 6)),
              Shadow(color: Colors.black, offset: Offset(10, 10)),
            ],
          ),
        ),
      ),
    );
  }
}

/// "FIGHT!" flash shown for a moment after the countdown ends.
class FightBanner extends StatelessWidget {
  const FightBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Center(
        child: Text(
          'FIGHT!',
          style: TextStyle(
            fontSize: 64,
            height: 1.0,
            fontWeight: FontWeight.w900,
            letterSpacing: 3,
            color: AppColors.gold,
            fontFamilyFallback: AppColors.pixelFontFallback,
            shadows: [
              Shadow(color: AppColors.crimson, offset: Offset(4, 4)),
              Shadow(color: Colors.black, offset: Offset(8, 8)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Centered message box used for waiting / paused / error states.
class ArenaMessageOverlay extends StatelessWidget {
  const ArenaMessageOverlay({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.footer,
    this.titleColor = AppColors.gold,
    this.icon,
  });

  final String title;
  final String? subtitle;
  final String? icon;
  final Color titleColor;
  final List<Widget> actions;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black.withValues(alpha: 0.62),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: AppColors.panel,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: AppColors.border, width: 2),
            boxShadow: const [
              BoxShadow(color: Color(0xCC000000), offset: Offset(0, 6), blurRadius: 0),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Text(
                  icon!,
                  style: TextStyle(fontSize: 34, color: titleColor, height: 1.0),
                ),
                const SizedBox(height: 8),
              ],
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2.0,
                  color: titleColor,
                  fontFamilyFallback: AppColors.pixelFontFallback,
                  shadows: const [Shadow(color: Colors.black, offset: Offset(2, 2))],
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 10),
                Text(
                  subtitle!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.muted, height: 1.45),
                ),
              ],
              if (footer != null) ...[
                const SizedBox(height: 12),
                footer!,
              ],
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 18),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 10,
                  children: actions,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// On-screen controls for touch devices: hold to move, tap jump/attack.
class TouchControls extends StatelessWidget {
  const TouchControls({super.key, required this.input, this.opacity = 0.9});

  final FighterInputState input;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        child: Opacity(
          opacity: opacity,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _HoldPad(
                label: 'LEFT',
                icon: Icons.arrow_back_rounded,
                onChanged: (down) => input.touchLeft = down,
              ),
              const SizedBox(width: 12),
              _HoldPad(
                label: 'RIGHT',
                icon: Icons.arrow_forward_rounded,
                onChanged: (down) => input.touchRight = down,
              ),
              const Spacer(),
              _TapPad(
                label: 'JUMP',
                icon: Icons.arrow_upward_rounded,
                color: AppColors.emerald,
                onPressed: input.pressJump,
              ),
              const SizedBox(width: 12),
              _TapPad(
                label: 'ATTACK',
                icon: Icons.bolt_rounded,
                color: AppColors.crimson,
                onPressed: input.pressAttack,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HoldPad extends StatefulWidget {
  const _HoldPad({
    required this.label,
    required this.icon,
    required this.onChanged,
  });

  final String label;
  final IconData icon;
  final ValueChanged<bool> onChanged;

  @override
  State<_HoldPad> createState() => _HoldPadState();
}

class _HoldPadState extends State<_HoldPad> {
  bool _down = false;

  void _set(bool value) {
    if (_down == value) return;
    _down = value;
    widget.onChanged(value);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    if (_down) widget.onChanged(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Hold to move ${widget.label.toLowerCase()}',
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: _PadFace(label: widget.label, icon: widget.icon, color: AppColors.sky, active: _down),
      ),
    );
  }
}

class _TapPad extends StatefulWidget {
  const _TapPad({
    required this.label,
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onPressed;

  @override
  State<_TapPad> createState() => _TapPadState();
}

class _TapPadState extends State<_TapPad> {
  bool _down = false;

  void _set(bool value) {
    if (_down == value) return;
    setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.label,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) {
          _set(true);
          widget.onPressed();
        },
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: _PadFace(
          label: widget.label,
          icon: widget.icon,
          color: widget.color,
          active: _down,
          big: true,
        ),
      ),
    );
  }
}

class _PadFace extends StatelessWidget {
  const _PadFace({
    required this.label,
    required this.icon,
    required this.color,
    required this.active,
    this.big = false,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool active;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final size = big ? 76.0 : 68.0;
    return AnimatedScale(
      scale: active ? 0.94 : 1.0,
      duration: const Duration(milliseconds: 60),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: active
              ? color.withValues(alpha: 0.42)
              : AppColors.bgDeep.withValues(alpha: 0.72),
          shape: BoxShape.circle,
          border: Border.all(
            color: color.withValues(alpha: active ? 1.0 : 0.8),
            width: 2.5,
          ),
          boxShadow: const [
            BoxShadow(color: Color(0xAA000000), offset: Offset(0, 3), blurRadius: 0),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: big ? 30 : 26),
            const SizedBox(height: 1),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 9.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.9,
                fontFamilyFallback: AppColors.pixelFontFallback,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
