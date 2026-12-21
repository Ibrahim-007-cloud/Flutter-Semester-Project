import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/app_theme.dart';
import '../core/error_text.dart';
import '../core/formatters.dart';
import '../core/pixel_ui.dart';
import '../core/session.dart';
import '../data/character_definitions.dart';
import '../models/user_profile.dart';
import '../services/user_profile_service.dart';
import '../widgets/character_preview.dart';

/// Account summary and backend-owned win/loss statistics.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.uid,
    required this.profileService,
    required this.onLogout,
    this.initialProfile,
  });

  final String uid;
  final UserProfileService profileService;
  final Future<void> Function() onLogout;
  final UserProfile? initialProfile;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  StreamSubscription<UserProfile?>? _sub;
  UserProfile? _profile;
  String? _error;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _profile = widget.initialProfile;
    _listen();
  }

  void _listen() {
    _sub?.cancel();
    setState(() {
      _loaded = false;
      _error = null;
    });
    _sub = widget.profileService.watchProfile(widget.uid).listen(
      (profile) {
        if (!mounted) return;
        setState(() {
          _profile = profile;
          _error = null;
          _loaded = true;
        });
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() {
          _error = describeFirestoreError(error);
          _loaded = true;
        });
      },
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'FIGHTER PROFILE',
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
                            'Account and career record',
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
              Expanded(child: _buildBody()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (!_loaded && _profile == null) {
      return const PixelLoading(message: 'LOADING PROFILE');
    }
    if (_error != null && _profile == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: PixelPanel(
              borderColor: AppColors.crimson,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off_rounded, color: AppColors.crimson, size: 34),
                  const SizedBox(height: 10),
                  const Text(
                    'COULD NOT LOAD PROFILE',
                    style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.2),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.muted, height: 1.4),
                  ),
                  const SizedBox(height: 14),
                  PixelButton(
                    label: 'RETRY',
                    icon: Icons.refresh_rounded,
                    style: PixelButtonStyle.primary,
                    onPressed: _listen,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    final profile = _profile;
    if (profile == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: PixelPanel(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.person_off_rounded, color: AppColors.muted, size: 34),
                  const SizedBox(height: 10),
                  const Text(
                    'PROFILE NOT FOUND',
                    style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.2),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'No users document exists for this account yet. Log out, then log in again to let the app create it.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted, height: 1.4),
                  ),
                  const SizedBox(height: 14),
                  PixelButton(
                    label: 'RELOAD',
                    icon: Icons.refresh_rounded,
                    style: PixelButtonStyle.primary,
                    onPressed: _listen,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 26),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _IdentityCard(profile: profile),
              const SizedBox(height: 16),
              _StatsGrid(profile: profile),
              const SizedBox(height: 16),
              PixelPanel(
                padding: const EdgeInsets.all(14),
                color: AppColors.panelAlt,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.verified_user_rounded, color: AppColors.emerald, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Matches played, wins, losses and win rate are updated only by the '
                        'trusted Cloud Functions backend when a match is recorded. '
                        'Offline results are queued from the result screen; online results are '
                        'applied when the host finishes the match. New totals can take a few '
                        'seconds to appear here.',
                        style: TextStyle(
                          color: AppColors.muted.withValues(alpha: 0.95),
                          height: 1.45,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  PixelButton(
                    label: 'BACK TO MENU',
                    icon: Icons.arrow_back_rounded,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  PixelButton(
                    label: 'LOG OUT',
                    icon: Icons.logout_rounded,
                    style: PixelButtonStyle.danger,
                    onPressed: widget.onLogout,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IdentityCard extends StatelessWidget {
  const _IdentityCard({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    final selected = AppSession.selectedCharacter.value;
    final definition = characterDefinition(selected);
    return PixelPanel(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 520;
          final identity = Row(
            children: [
              Container(
                width: 78,
                height: 78,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.gold,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFFFE3A1), width: 2),
                  boxShadow: const [
                    BoxShadow(color: Color(0xAA000000), offset: Offset(0, 4), blurRadius: 0),
                  ],
                ),
                child: Text(
                  profile.initial,
                  style: const TextStyle(
                    color: AppColors.bg,
                    fontSize: 36,
                    fontWeight: FontWeight.w900,
                    fontFamilyFallback: AppColors.pixelFontFallback,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      profile.username,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      profile.email,
                      style: const TextStyle(color: AppColors.muted, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        PixelTag('MEMBER SINCE ${formatDate(profile.createdAt).toUpperCase()}'),
                        PixelTag('FAVORITE: ${definition.displayName.toUpperCase()}', color: definition.accentColor),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          );

          final favorite = SizedBox(
            width: narrow ? double.infinity : 168,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CharacterPreview(characterId: selected, showGroundGlow: false),
                const SizedBox(height: 4),
                Text(
                  '${definition.displayName} · IDLE',
                  style: TextStyle(
                    color: definition.accentColor,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                    fontFamilyFallback: AppColors.pixelFontFallback,
                  ),
                ),
              ],
            ),
          );

          if (narrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [identity, const SizedBox(height: 10), favorite],
            );
          }
          return Row(
            children: [Expanded(child: identity), const SizedBox(width: 12), favorite],
          );
        },
      ),
    );
  }
}

class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    final items = <_StatItem>[
      _StatItem('MATCHES PLAYED', '${profile.matchesPlayed}', AppColors.text, 'All recorded fights'),
      _StatItem('WINS', '${profile.matchesWon}', AppColors.emerald, 'Victories'),
      _StatItem('LOSSES', '${profile.matchesLost}', AppColors.crimson, 'Defeats'),
      _StatItem('WIN RATE', profile.winRateLabel, AppColors.gold, 'Wins / played'),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 700 ? 4 : 2;
        const spacing = 12.0;
        final width = (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final item in items)
                  SizedBox(width: width, child: _StatCard(item: item)),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: profile.winRate,
                minHeight: 10,
                backgroundColor: AppColors.bgDeep,
                color: AppColors.gold,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StatItem {
  const _StatItem(this.label, this.value, this.color, this.caption);

  final String label;
  final String value;
  final Color color;
  final String caption;
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.item});

  final _StatItem item;

  @override
  Widget build(BuildContext context) {
    return PixelPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.label,
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.3,
              fontFamilyFallback: AppColors.pixelFontFallback,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              item.value,
              style: TextStyle(
                color: item.color,
                fontSize: 32,
                height: 1.0,
                fontWeight: FontWeight.w900,
                fontFamilyFallback: AppColors.pixelFontFallback,
                shadows: const [Shadow(color: Colors.black, offset: Offset(2, 2))],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.muted, fontSize: 11),
          ),
        ],
      ),
    );
  }
}
