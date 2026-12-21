import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_theme.dart';
import '../data/character_definitions.dart';
import '../game/rendering/character_preview_game.dart';

/// Framed, self-animating idle preview of one fighter.
///
/// The preview runs its own [CharacterPreviewGame] (independent from the
/// combat simulation) so the character selection screen keeps animating while
/// a match is being configured or a previous match screen is being disposed.
class CharacterPreview extends StatefulWidget {
  const CharacterPreview({
    super.key,
    required this.characterId,
    this.showGroundGlow = true,
  });

  final CharacterId characterId;
  final bool showGroundGlow;

  @override
  State<CharacterPreview> createState() => _CharacterPreviewState();
}

class _CharacterPreviewState extends State<CharacterPreview> {
  late CharacterPreviewGame _game;

  @override
  void initState() {
    super.initState();
    _game = CharacterPreviewGame(characterId: widget.characterId);
  }

  @override
  void didUpdateWidget(covariant CharacterPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.characterId != widget.characterId) {
      // Replace the whole game so the new sheet never reuses the old actor.
      _game = CharacterPreviewGame(characterId: widget.characterId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = characterDefinition(widget.characterId).accentColor;
    return AspectRatio(
      aspectRatio: CharacterPreviewGame.stageWidth / CharacterPreviewGame.stageHeight,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0, -0.15),
              radius: 0.95,
              colors: [
                accent.withValues(alpha: 0.22),
                const Color(0xFF1B1530),
                AppColors.bgDeep,
              ],
              stops: const [0.0, 0.58, 1.0],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (widget.showGroundGlow)
                Align(
                  alignment: const Alignment(0, 0.78),
                  child: FractionallySizedBox(
                    widthFactor: 0.72,
                    heightFactor: 0.10,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: RadialGradient(
                          colors: [
                            accent.withValues(alpha: 0.35),
                            accent.withValues(alpha: 0.0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              GameWidget<CharacterPreviewGame>(
                key: ValueKey('preview_${widget.characterId.name}'),
                game: _game,
                loadingBuilder: (context) => const Center(
                  child: SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  ),
                ),
                errorBuilder: (context, error) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      'Sprite could not be loaded.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
