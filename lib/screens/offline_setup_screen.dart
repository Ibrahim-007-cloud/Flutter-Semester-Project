import 'package:material_ui/material_ui.dart';

import '../core/app_theme.dart';
import '../core/pixel_ui.dart';
import '../core/session.dart';
import '../data/character_definitions.dart';
import '../data/level_definitions.dart';
import '../game/simulation/bot_controller.dart';
import '../services/stats_service.dart';
import '../widgets/character_preview.dart';
import 'offline_game_screen.dart';

/// Offline match configuration: own fighter, CPU fighter, level, difficulty.
class OfflineSetupScreen extends StatefulWidget {
  const OfflineSetupScreen({
    super.key,
    required this.uid,
    required this.username,
    this.statsService,
  });

  final String uid;
  final String username;
  final StatsService? statsService;

  @override
  State<OfflineSetupScreen> createState() => _OfflineSetupScreenState();
}

class _OfflineSetupScreenState extends State<OfflineSetupScreen> {
  late CharacterId _playerCharacter = AppSession.selectedCharacter.value;
  CharacterId _opponentCharacter = CharacterId.skeleton;
  LevelDefinition _level = kLevels.first;
  BotDifficulty _difficulty = BotDifficulty.medium;

  void _start() {
    final config = OfflineMatchConfig(
      uid: widget.uid,
      username: widget.username,
      playerCharacter: _playerCharacter,
      opponentCharacter: _opponentCharacter,
      level: _level,
      difficulty: _difficulty,
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OfflineGameScreen(
          config: config,
          statsService: widget.statsService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final playerDef = characterDefinition(_playerCharacter);
    final opponentDef = characterDefinition(_opponentCharacter);

    final preview = PixelPanel(
      borderColor: playerDef.accentColor.withValues(alpha: 0.8),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PixelTag('PLAYER 1', color: playerDef.accentColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  widget.username.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.1,
                    fontFamilyFallback: AppColors.pixelFontFallback,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          CharacterPreview(characterId: _playerCharacter),
          const SizedBox(height: 10),
          Text(
            playerDef.displayName.toUpperCase(),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 26,
              height: 1.0,
              fontWeight: FontWeight.w900,
              letterSpacing: 2.2,
              color: playerDef.accentColor,
              fontFamilyFallback: AppColors.pixelFontFallback,
              shadows: const [
                Shadow(color: AppColors.crimson, offset: Offset(2, 2)),
                Shadow(color: Colors.black, offset: Offset(4, 4)),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            playerDef.title,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted, fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.circle, size: 8, color: AppColors.emerald),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'VS  ${opponentDef.displayName.toUpperCase()}  ·  ${_difficulty.label.toUpperCase()}  ·  ${_level.displayName.toUpperCase()}',
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.9,
                    fontFamilyFallback: AppColors.pixelFontFallback,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    final form = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionLabel('1 · YOUR FIGHTER'),
        _CharacterRow(
          selected: _playerCharacter,
          onSelected: (id) => setState(() => _playerCharacter = id),
        ),
        const SizedBox(height: 14),
        const _SectionLabel('2 · OPPONENT (CPU)'),
        _CharacterRow(
          selected: _opponentCharacter,
          onSelected: (id) => setState(() => _opponentCharacter = id),
        ),
        const SizedBox(height: 14),
        const _SectionLabel('3 · LEVEL'),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < kLevels.length; i++) ...[
              Expanded(
                child: _LevelCard(
                  level: kLevels[i],
                  selected: _level.id == kLevels[i].id,
                  onTap: () => setState(() => _level = kLevels[i]),
                ),
              ),
              if (i != kLevels.length - 1) const SizedBox(width: 10),
            ],
          ],
        ),
        const SizedBox(height: 14),
        const _SectionLabel('4 · DIFFICULTY'),
        Row(
          children: [
            for (final difficulty in BotDifficulty.values) ...[
              Expanded(
                child: _ChoiceButton(
                  label: difficulty.label.toUpperCase(),
                  selected: _difficulty == difficulty,
                  color: difficulty == BotDifficulty.hard
                      ? AppColors.crimson
                      : difficulty == BotDifficulty.medium
                          ? AppColors.gold
                          : AppColors.emerald,
                  onTap: () => setState(() => _difficulty = difficulty),
                ),
              ),
              if (difficulty != BotDifficulty.values.last) const SizedBox(width: 8),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Text(
          _difficulty.description,
          style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.4),
        ),
      ],
    );

    return Scaffold(
      body: ArenaBackdrop(
        image: 'assets/images/background_1.png',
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
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'OFFLINE MATCH',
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
                            'Configure your duel against the CPU',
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
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 940;
                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 22),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1080),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (wide)
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(flex: 9, child: preview),
                                    const SizedBox(width: 20),
                                    Expanded(flex: 11, child: form),
                                  ],
                                )
                              else ...[
                                Center(
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 430),
                                    child: preview,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                form,
                              ],
                              const SizedBox(height: 18),
                              PixelButton(
                                label: 'START MATCH',
                                icon: Icons.play_arrow_rounded,
                                style: PixelButtonStyle.primary,
                                expand: true,
                                onPressed: _start,
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'Desktop: A / D or arrow keys to move · Space to jump · J to attack\n'
                                'Mobile: on-screen left / right / jump / attack buttons · Pause is available only offline',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 11,
                                  height: 1.5,
                                  fontFamilyFallback: AppColors.pixelFontFallback,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.muted,
          fontSize: 11,
          fontWeight: FontWeight.w900,
          letterSpacing: 1.5,
          fontFamilyFallback: AppColors.pixelFontFallback,
        ),
      ),
    );
  }
}

class _CharacterRow extends StatelessWidget {
  const _CharacterRow({required this.selected, required this.onSelected});

  final CharacterId selected;
  final ValueChanged<CharacterId> onSelected;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final id in CharacterId.values) ...[
          Expanded(
            child: _CharacterChoice(
              id: id,
              selected: selected == id,
              onTap: () => onSelected(id),
            ),
          ),
          if (id != CharacterId.values.last) const SizedBox(width: 8),
        ],
      ],
    );
  }
}

class _CharacterChoice extends StatelessWidget {
  const _CharacterChoice({
    required this.id,
    required this.selected,
    required this.onTap,
  });

  final CharacterId id;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final def = characterDefinition(id);
    final accent = def.accentColor;
    return Semantics(
      button: true,
      selected: selected,
      label: def.displayName,
      child: Material(
        color: selected ? AppColors.panelAlt : AppColors.panel,
        borderRadius: BorderRadius.circular(5),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(5),
          child: Container(
            padding: const EdgeInsets.fromLTRB(5, 5, 5, 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(5),
              border: Border.all(
                color: selected ? accent : AppColors.border,
                width: 2,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CharacterPreview(characterId: id, showGroundGlow: false),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (selected) ...[
                      Icon(Icons.check_circle_rounded, size: 13, color: accent),
                      const SizedBox(width: 4),
                    ],
                    Flexible(
                      child: Text(
                        def.displayName.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: selected ? accent : AppColors.text,
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.9,
                          fontFamilyFallback: AppColors.pixelFontFallback,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LevelCard extends StatelessWidget {
  const _LevelCard({
    required this.level,
    required this.selected,
    required this.onTap,
  });

  final LevelDefinition level;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = Color(level.accentColorValue);
    return Semantics(
      button: true,
      selected: selected,
      label: 'Level ${level.displayName}',
      child: Material(
        color: selected ? AppColors.panelAlt : AppColors.panel,
        borderRadius: BorderRadius.circular(5),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(5),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(5),
              border: Border.all(
                color: selected ? accent : AppColors.border,
                width: 2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AspectRatio(
                  aspectRatio: 8 / 5,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(
                        level.cardImage,
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.none,
                        errorBuilder: (_, _, _) => Container(color: AppColors.bgDeep),
                      ),
                      if (selected)
                        Positioned(
                          top: 6,
                          left: 6,
                          child: PixelTag('SELECTED', color: accent),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 9),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        level.displayName.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: selected ? accent : AppColors.text,
                          fontWeight: FontWeight.w900,
                          fontSize: 12,
                          letterSpacing: 0.9,
                          fontFamilyFallback: AppColors.pixelFontFallback,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        level.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.muted, fontSize: 10.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChoiceButton extends StatelessWidget {
  const _ChoiceButton({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? color.withValues(alpha: 0.2) : AppColors.panel,
        borderRadius: BorderRadius.circular(4),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(4),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: selected ? color : AppColors.border,
                width: 2,
              ),
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? color : AppColors.text,
                fontWeight: FontWeight.w900,
                fontSize: 12,
                letterSpacing: 1.0,
                fontFamilyFallback: AppColors.pixelFontFallback,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
