import 'package:material_ui/material_ui.dart';

import '../core/app_theme.dart';
import '../core/pixel_ui.dart';
import '../core/session.dart';
import '../data/character_definitions.dart';
import '../widgets/character_preview.dart';

/// Roster screen with a large animated idle preview and per-fighter details.
class CharacterSelectScreen extends StatefulWidget {
  const CharacterSelectScreen({super.key, this.initial});

  final CharacterId? initial;

  @override
  State<CharacterSelectScreen> createState() => _CharacterSelectScreenState();
}

class _CharacterSelectScreenState extends State<CharacterSelectScreen> {
  late CharacterId _selected =
      widget.initial ?? AppSession.selectedCharacter.value;

  void _select(CharacterId id) {
    if (_selected == id) return;
    setState(() => _selected = id);
  }

  void _confirm() {
    AppSession.selectedCharacter.value = _selected;
    final definition = characterDefinition(_selected);
    setState(() {});
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${definition.displayName} is now your fighter.'),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final definition = characterDefinition(_selected);
    return Scaffold(
      body: ArenaBackdrop(
        image: 'assets/images/background_1.png',
        child: SafeArea(
          child: Column(
            children: [
              _Header(definition: definition),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 920;
                    final preview = _PreviewStage(definition: definition);
                    final details = _DetailsColumn(
                      definition: definition,
                      isFavorite: AppSession.selectedCharacter.value == _selected,
                      onConfirm: _confirm,
                      selected: _selected,
                      onSelect: _select,
                    );
                    if (wide) {
                      return SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(22, 8, 22, 22),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1120),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(flex: 11, child: preview),
                                const SizedBox(width: 22),
                                Expanded(flex: 10, child: details),
                              ],
                            ),
                          ),
                        ),
                      );
                    }
                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 460),
                              child: preview,
                            ),
                          ),
                          const SizedBox(height: 16),
                          details,
                        ],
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

class _Header extends StatelessWidget {
  const _Header({required this.definition});

  final CharacterDefinition definition;

  @override
  Widget build(BuildContext context) {
    return Padding(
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
                  'CHARACTER SELECTION',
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
                  'Pick the fighter that fits your style',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          PixelTag(definition.displayName, color: definition.accentColor),
        ],
      ),
    );
  }
}

class _PreviewStage extends StatelessWidget {
  const _PreviewStage({required this.definition});

  final CharacterDefinition definition;

  @override
  Widget build(BuildContext context) {
    return PixelPanel(
      padding: const EdgeInsets.all(14),
      borderColor: definition.accentColor.withValues(alpha: 0.8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PixelTag('IDLE PREVIEW · LIVE', color: definition.accentColor),
              const Spacer(),
              Text(
                '${definition.stats.maxHealth} HP',
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                  fontFamilyFallback: AppColors.pixelFontFallback,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          CharacterPreview(characterId: definition.id),
          const SizedBox(height: 12),
          Text(
            definition.displayName.toUpperCase(),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 34,
              height: 1.0,
              fontWeight: FontWeight.w900,
              letterSpacing: 3,
              color: definition.accentColor,
              fontFamilyFallback: AppColors.pixelFontFallback,
              shadows: const [
                Shadow(color: AppColors.crimson, offset: Offset(3, 3)),
                Shadow(color: Colors.black, offset: Offset(5, 5)),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            definition.title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.text,
              fontWeight: FontWeight.w700,
              fontSize: 13,
              letterSpacing: 1.0,
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailsColumn extends StatelessWidget {
  const _DetailsColumn({
    required this.definition,
    required this.isFavorite,
    required this.onConfirm,
    required this.selected,
    required this.onSelect,
  });

  final CharacterDefinition definition;
  final bool isFavorite;
  final VoidCallback onConfirm;
  final CharacterId selected;
  final ValueChanged<CharacterId> onSelect;

  @override
  Widget build(BuildContext context) {
    final accent = definition.accentColor;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PixelPanel(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                definition.description,
                style: const TextStyle(color: AppColors.text, height: 1.5, fontSize: 14),
              ),
              const SizedBox(height: 14),
              _StatRow(label: 'POWER', value: definition.stats.powerRating, color: accent),
              const SizedBox(height: 8),
              _StatRow(label: 'SPEED', value: definition.stats.speedRating, color: accent),
              const SizedBox(height: 8),
              _StatRow(label: 'REACH', value: definition.stats.reachRating, color: accent),
              const SizedBox(height: 14),
              const Divider(height: 1),
              const SizedBox(height: 12),
              Text(
                definition.stats.attacks.length > 1 ? 'ALTERNATING ATTACKS' : 'ATTACK',
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.4,
                  fontFamilyFallback: AppColors.pixelFontFallback,
                ),
              ),
              const SizedBox(height: 6),
              for (var i = 0; i < definition.stats.attacks.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    'ATK ${definition.stats.attacks[i].damage} DMG  ·  '
                    'REACH ${definition.stats.attacks[i].rangeEnd.round()}  ·  '
                    'COOLDOWN ${definition.stats.attacks[i].cooldown.toStringAsFixed(2)}s',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                      fontFamilyFallback: AppColors.pixelFontFallback,
                    ),
                  ),
                ),
              if (definition.fallbackNotes.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.bgDeep,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: AppColors.border, width: 1.2),
                  ),
                  child: Text(
                    'SPRITE NOTE  ${definition.fallbackNotes.join(' ')}',
                    style: const TextStyle(color: AppColors.muted, fontSize: 11, height: 1.4),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'ROSTER · TAP TO PREVIEW',
          style: TextStyle(
            color: AppColors.muted,
            fontSize: 11,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.5,
            fontFamilyFallback: AppColors.pixelFontFallback,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final id in CharacterId.values) ...[
              Expanded(
                child: _RosterCard(
                  id: id,
                  selected: selected == id,
                  onTap: () => onSelect(id),
                ),
              ),
              if (id != CharacterId.values.last) const SizedBox(width: 10),
            ],
          ],
        ),
        const SizedBox(height: 16),
        PixelButton(
          label: isFavorite ? 'CURRENT FIGHTER' : 'SET AS MY FIGHTER',
          icon: isFavorite ? Icons.check_circle_rounded : Icons.verified_rounded,
          style: isFavorite ? PixelButtonStyle.secondary : PixelButtonStyle.primary,
          expand: true,
          onPressed: isFavorite ? null : onConfirm,
        ),
      ],
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({required this.label, required this.value, required this.color});

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label $value out of 5',
      child: Row(
        children: [
          SizedBox(
            width: 58,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 11,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.1,
                fontFamilyFallback: AppColors.pixelFontFallback,
              ),
            ),
          ),
          for (var i = 0; i < 5; i++)
            Expanded(
              child: Container(
                height: 13,
                margin: const EdgeInsets.only(right: 6),
                decoration: BoxDecoration(
                  color: i < value ? color : AppColors.bgDeep,
                  borderRadius: BorderRadius.circular(2),
                  border: Border.all(
                    color: i < value ? color : AppColors.border,
                    width: 1.5,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RosterCard extends StatelessWidget {
  const _RosterCard({
    required this.id,
    required this.selected,
    required this.onTap,
  });

  final CharacterId id;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final definition = characterDefinition(id);
    final accent = definition.accentColor;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Preview ${definition.displayName}',
      child: Material(
        color: selected ? AppColors.panelAlt : AppColors.panel,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: selected ? accent : AppColors.border,
                width: 2,
              ),
              boxShadow: const [
                BoxShadow(color: Color(0x99000000), offset: Offset(0, 3), blurRadius: 0),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CharacterPreview(characterId: id, showGroundGlow: false),
                const SizedBox(height: 4),
                Text(
                  definition.displayName.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? accent : AppColors.text,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                    fontFamilyFallback: AppColors.pixelFontFallback,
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
