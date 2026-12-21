import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';

/// Bordered panel used for every card / menu group.
class PixelPanel extends StatelessWidget {
  const PixelPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.color = AppColors.panel,
    this.borderColor = AppColors.border,
    this.radius = 6,
    this.shadow = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color borderColor;
  final double radius;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor, width: 2),
        boxShadow: shadow
            ? const [
                BoxShadow(
                  color: Color(0x99000000),
                  offset: Offset(0, 5),
                  blurRadius: 0,
                ),
              ]
            : null,
      ),
      child: child,
    );
  }
}

enum PixelButtonStyle { primary, secondary, danger, ghost, emerald }

/// Chunky, high-contrast button that fits the arcade theme.
class PixelButton extends StatelessWidget {
  const PixelButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.style = PixelButtonStyle.secondary,
    this.expand = false,
    this.loading = false,
    this.compact = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final PixelButtonStyle style;
  final bool expand;
  final bool loading;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final effectiveOnPressed = loading ? null : onPressed;

    final (Color bg, Color fg, Color side) = switch (style) {
      PixelButtonStyle.primary => (
          AppColors.gold,
          AppColors.bg,
          const Color(0xFFFFE3A1),
        ),
      PixelButtonStyle.secondary => (
          AppColors.panelAlt,
          AppColors.text,
          AppColors.border,
        ),
      PixelButtonStyle.danger => (
          const Color(0xFF3A1620),
          const Color(0xFFFFB3B3),
          AppColors.crimson,
        ),
      PixelButtonStyle.emerald => (
          AppColors.emerald,
          AppColors.bg,
          const Color(0xFF9BF0D6),
        ),
      PixelButtonStyle.ghost => (
          Colors.transparent,
          AppColors.muted,
          Colors.transparent,
        ),
    };

    final child = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading) ...[
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: fg,
            ),
          ),
          const SizedBox(width: 10),
        ] else if (icon != null) ...[
          Icon(icon, size: compact ? 16 : 18, color: fg),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: fg,
              fontWeight: FontWeight.w900,
              fontSize: compact ? 12 : 14,
              letterSpacing: 1.1,
              fontFamilyFallback: AppColors.pixelFontFallback,
            ),
          ),
        ),
      ],
    );

    final buttonStyle = ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => effectiveOnPressed == null && !loading
            ? AppColors.panelAlt
            : bg,
      ),
      foregroundColor: WidgetStatePropertyAll(fg),
      overlayColor: WidgetStatePropertyAll(fg.withValues(alpha: 0.12)),
      elevation: const WidgetStatePropertyAll(0),
      shadowColor: const WidgetStatePropertyAll(Colors.transparent),
      side: WidgetStatePropertyAll(
        BorderSide(
          color: effectiveOnPressed == null && !loading
              ? AppColors.border
              : side,
          width: 2,
        ),
      ),
      padding: WidgetStatePropertyAll(
        EdgeInsets.symmetric(
          horizontal: compact ? 12 : 18,
          vertical: compact ? 9 : 13,
        ),
      ),
      minimumSize: WidgetStatePropertyAll(
        Size(expand ? double.infinity : 0, compact ? 36 : 46),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
    );

    if (style == PixelButtonStyle.ghost) {
      return TextButton(
        onPressed: effectiveOnPressed,
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(
            effectiveOnPressed == null ? AppColors.muted : AppColors.gold,
          ),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          ),
        ),
        child: child,
      );
    }

    return ElevatedButton(
      onPressed: effectiveOnPressed,
      style: buttonStyle,
      child: child,
    );
  }
}

/// Compact uppercase label used above sections.
class PixelTag extends StatelessWidget {
  const PixelTag(
    this.text, {
    super.key,
    this.color = AppColors.muted,
    this.background = AppColors.bgDeep,
  });

  final String text;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: color.withValues(alpha: 0.55), width: 1.2),
      ),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.w900,
          letterSpacing: 1.3,
          fontFamilyFallback: AppColors.pixelFontFallback,
        ),
      ),
    );
  }
}

/// Decorative "PIXEL BLADES" wordmark with a hard drop shadow.
class GameWordmark extends StatelessWidget {
  const GameWordmark({
    super.key,
    this.fontSize = 44,
    this.align = TextAlign.center,
  });

  final double fontSize;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: align == TextAlign.center
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'PIXEL BLADES',
          textAlign: align,
          style: TextStyle(
            fontSize: fontSize,
            height: 1.0,
            fontWeight: FontWeight.w900,
            letterSpacing: fontSize * 0.06,
            color: AppColors.gold,
            fontFamilyFallback: AppColors.pixelFontFallback,
            shadows: [
              Shadow(
                color: AppColors.crimson.withValues(alpha: 0.85),
                offset: Offset(fontSize * 0.06, fontSize * 0.06),
              ),
              Shadow(
                color: Colors.black,
                offset: Offset(fontSize * 0.1, fontSize * 0.1),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'THREE FIGHTERS  ·  TWO REALMS  ·  ONE VICTOR',
          textAlign: align,
          style: TextStyle(
            color: AppColors.muted,
            fontSize: (fontSize * 0.24).clamp(9.0, 13.0),
            fontWeight: FontWeight.w700,
            letterSpacing: 2.0,
            fontFamilyFallback: AppColors.pixelFontFallback,
          ),
        ),
      ],
    );
  }
}

/// Small spinner + message for full-screen loading states.
class PixelLoading extends StatelessWidget {
  const PixelLoading({super.key, this.message = 'LOADING'});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 34,
            height: 34,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
          const SizedBox(height: 16),
          Text(
            message,
            style: const TextStyle(
              color: AppColors.muted,
              fontWeight: FontWeight.w800,
              letterSpacing: 2,
              fontSize: 12,
              fontFamilyFallback: AppColors.pixelFontFallback,
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared dim backdrop with a vignette, used behind menus.
class ArenaBackdrop extends StatelessWidget {
  const ArenaBackdrop({super.key, required this.child, this.image = 'assets/images/background_0.png'});

  final Widget child;
  final String image;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF151030), AppColors.bg, AppColors.bgDeep],
            ),
          ),
        ),
        Opacity(
          opacity: 0.36,
          child: Image.asset(
            image,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.none,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.35),
                Colors.black.withValues(alpha: 0.72),
              ],
            ),
          ),
        ),
        child,
      ],
    );
  }
}
