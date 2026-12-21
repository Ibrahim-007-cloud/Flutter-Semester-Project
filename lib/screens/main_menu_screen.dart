import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/app_theme.dart';
import '../core/error_text.dart';
import '../core/pixel_ui.dart';
import '../core/session.dart';
import '../data/character_definitions.dart';
import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../services/stats_service.dart';
import '../services/user_profile_service.dart';
import '../widgets/character_preview.dart';
import 'character_select_screen.dart';
import 'matchmaking_screen.dart';
import 'offline_setup_screen.dart';
import 'profile_screen.dart';

/// Main menu: Play Offline, Play Online, Character Selection, Profile, Logout.
class MainMenuScreen extends StatefulWidget {
  const MainMenuScreen({
    super.key,
    required this.uid,
    this.profileService,
    this.authService,
    this.statsService,
  });

  final String uid;
  final UserProfileService? profileService;
  final AuthService? authService;
  final StatsService? statsService;

  @override
  State<MainMenuScreen> createState() => _MainMenuScreenState();
}

class _MainMenuScreenState extends State<MainMenuScreen> {
  late final UserProfileService _profiles =
      widget.profileService ?? UserProfileService();
  late final AuthService _auth = widget.authService ?? AuthService(profiles: _profiles);
  late final StatsService _stats = widget.statsService ?? StatsService();

  StreamSubscription<UserProfile?>? _profileSub;
  UserProfile? _profile;
  String? _profileError;
  bool _profileLoaded = false;
  bool _loggingOut = false;

  @override
  void initState() {
    super.initState();
    _profileSub = _profiles.watchProfile(widget.uid).listen(
      (profile) {
        if (!mounted) return;
        setState(() {
          _profile = profile;
          _profileError = null;
          _profileLoaded = true;
        });
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() {
          _profileError = describeFirestoreError(error);
          _profileLoaded = true;
        });
      },
    );
  }

  @override
  void dispose() {
    _profileSub?.cancel();
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Returns the profile needed to start a match, fetching it once if the
  /// live stream has not delivered it yet.
  Future<UserProfile?> _ensureProfile() async {
    if (_profile != null) return _profile;
    try {
      final fetched = await _profiles.fetchProfile(widget.uid);
      if (fetched != null && mounted) {
        setState(() {
          _profile = fetched;
          _profileError = null;
          _profileLoaded = true;
        });
      }
      return fetched;
    } catch (error) {
      _snack(describeFirestoreError(error));
      return null;
    }
  }

  Future<void> _openOffline() async {
    final profile = await _ensureProfile();
    if (!mounted) return;
    if (profile == null) {
      _snack('Your fighter profile could not be loaded. Check your connection and Firestore rules.');
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OfflineSetupScreen(
          uid: widget.uid,
          username: profile.username,
          statsService: _stats,
        ),
      ),
    );
  }

  Future<void> _openOnline() async {
    final profile = await _ensureProfile();
    if (!mounted) return;
    if (profile == null) {
      _snack('Your fighter profile could not be loaded. Check your connection and Firestore rules.');
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MatchmakingScreen(
          uid: widget.uid,
          username: profile.username,
          characterId: AppSession.selectedCharacter.value,
        ),
      ),
    );
  }

  Future<void> _openCharacterSelect() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CharacterSelectScreen(
          initial: AppSession.selectedCharacter.value,
        ),
      ),
    );
  }

  Future<void> _openProfile() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProfileScreen(
          uid: widget.uid,
          profileService: _profiles,
          initialProfile: _profile,
          onLogout: _logout,
        ),
      ),
    );
  }

  Future<void> _logout() async {
    if (_loggingOut) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('LOG OUT?'),
        content: const Text(
          'You will be returned to the login screen. Your fighter profile and stats stay saved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('CANCEL'),
          ),
          PixelButton(
            label: 'LOG OUT',
            icon: Icons.logout_rounded,
            style: PixelButtonStyle.danger,
            compact: true,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _loggingOut = true);
    try {
      // Close any pushed screens (menu, profile, ...) before signing out so
      // the auth gate shows the login screen as the only route.
      Navigator.of(context, rootNavigator: true).popUntil((route) => route.isFirst);
      await _auth.signOut();
    } catch (error) {
      if (mounted) {
        setState(() => _loggingOut = false);
        _snack(describeAuthError(error));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ArenaBackdrop(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 880;
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - 44,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1040),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _Header(
                            profile: _profile,
                            loaded: _profileLoaded,
                            error: _profileError,
                            onRetry: () {
                              setState(() {
                                _profileLoaded = false;
                                _profileError = null;
                              });
                              _profileSub?.cancel();
                              _profileSub = _profiles.watchProfile(widget.uid).listen(
                                (profile) {
                                  if (!mounted) return;
                                  setState(() {
                                    _profile = profile;
                                    _profileError = null;
                                    _profileLoaded = true;
                                  });
                                },
                                onError: (Object error) {
                                  if (!mounted) return;
                                  setState(() {
                                    _profileError = describeFirestoreError(error);
                                    _profileLoaded = true;
                                  });
                                },
                              );
                            },
                          ),
                          const SizedBox(height: 22),
                          if (wide)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(flex: 5, child: _buildMenuColumn()),
                                const SizedBox(width: 22),
                                Expanded(flex: 6, child: _buildHeroCard()),
                              ],
                            )
                          else ...[
                            _buildHeroCard(),
                            const SizedBox(height: 18),
                            _buildMenuColumn(),
                          ],
                          const SizedBox(height: 18),
                          const Text(
                            'Move: A / D or ← / →   ·   Jump: Space   ·   Attack: J   ·   Touch controls on mobile',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 11.5,
                              letterSpacing: 0.4,
                              fontFamilyFallback: AppColors.pixelFontFallback,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildMenuColumn() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MenuTile(
          title: 'PLAY OFFLINE',
          subtitle: 'Fight the CPU · choose your fighter, opponent, stage and difficulty',
          icon: Icons.sports_martial_arts_rounded,
          accent: AppColors.gold,
          primary: true,
          onTap: _openOffline,
        ),
        const SizedBox(height: 12),
        _MenuTile(
          title: 'PLAY ONLINE',
          subtitle: 'Random matchmaking · host-authoritative duel with live sync',
          icon: Icons.public_rounded,
          accent: AppColors.emerald,
          primary: true,
          onTap: _openOnline,
        ),
        const SizedBox(height: 12),
        _MenuTile(
          title: 'CHARACTER SELECTION',
          subtitle: 'Study the three fighters and set your favorite',
          icon: Icons.style_rounded,
          accent: AppColors.violet,
          onTap: _openCharacterSelect,
        ),
        const SizedBox(height: 12),
        _MenuTile(
          title: 'PROFILE',
          subtitle: 'Account details, wins, losses and win rate',
          icon: Icons.person_rounded,
          accent: AppColors.sky,
          onTap: _openProfile,
        ),
        const SizedBox(height: 12),
        _MenuTile(
          title: _loggingOut ? 'LOGGING OUT…' : 'LOGOUT',
          subtitle: 'End this session on this device',
          icon: Icons.logout_rounded,
          accent: AppColors.crimson,
          onTap: _loggingOut ? null : _logout,
        ),
      ],
    );
  }

  Widget _buildHeroCard() {
    return ValueListenableBuilder<CharacterId>(
      valueListenable: AppSession.selectedCharacter,
      builder: (context, character, _) {
        final definition = characterDefinition(character);
        return PixelPanel(
          borderColor: definition.accentColor.withValues(alpha: 0.8),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const PixelTag('YOUR FIGHTER', color: AppColors.gold),
                  const Spacer(),
                  Text(
                    'ROSTER 3/3',
                    style: TextStyle(
                      color: AppColors.muted.withValues(alpha: 0.9),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.4,
                      fontFamilyFallback: AppColors.pixelFontFallback,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              CharacterPreview(characterId: character),
              const SizedBox(height: 10),
              Text(
                definition.displayName.toUpperCase(),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2.0,
                  color: AppColors.text,
                  fontFamilyFallback: AppColors.pixelFontFallback,
                  shadows: [Shadow(color: Colors.black, offset: Offset(2, 2))],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                definition.title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: definition.accentColor,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                definition.description,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted, height: 1.45, fontSize: 13),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.profile,
    required this.loaded,
    required this.error,
    required this.onRetry,
  });

  final UserProfile? profile;
  final bool loaded;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 620;
        final title = GameWordmark(fontSize: narrow ? 32 : 42, align: TextAlign.left);
        final chip = _ProfileChip(
          profile: profile,
          loaded: loaded,
          error: error,
          onRetry: onRetry,
        );
        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, const SizedBox(height: 12), chip],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [Expanded(child: title), const SizedBox(width: 16), chip],
        );
      },
    );
  }
}

class _ProfileChip extends StatelessWidget {
  const _ProfileChip({
    required this.profile,
    required this.loaded,
    required this.error,
    required this.onRetry,
  });

  final UserProfile? profile;
  final bool loaded;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (!loaded) {
      return const PixelPanel(
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
            SizedBox(width: 10),
            Text('LOADING PROFILE…', style: TextStyle(color: AppColors.muted, fontSize: 11)),
          ],
        ),
      );
    }
    if (error != null) {
      return PixelPanel(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        borderColor: AppColors.crimson,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, color: AppColors.crimson, size: 18),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Profile unavailable',
                style: const TextStyle(color: AppColors.crimson, fontWeight: FontWeight.w700, fontSize: 12),
              ),
            ),
            const SizedBox(width: 8),
            PixelButton(
              label: 'RETRY',
              compact: true,
              style: PixelButtonStyle.secondary,
              onPressed: onRetry,
            ),
          ],
        ),
      );
    }
    if (profile == null) {
      return PixelPanel(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        borderColor: AppColors.crimson,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Profile not found', style: TextStyle(color: AppColors.crimson, fontSize: 12)),
            const SizedBox(width: 8),
            PixelButton(label: 'RELOAD', compact: true, onPressed: onRetry),
          ],
        ),
      );
    }
    final p = profile!;
    return PixelPanel(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.gold,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: const Color(0xFFFFE3A1), width: 2),
            ),
            child: Text(
              p.initial,
              style: const TextStyle(
                color: AppColors.bg,
                fontWeight: FontWeight.w900,
                fontSize: 18,
                fontFamilyFallback: AppColors.pixelFontFallback,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                p.username,
                style: const TextStyle(
                  color: AppColors.text,
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${p.matchesWon}W · ${p.matchesLost}L · ${p.winRateLabel}',
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  fontFamilyFallback: AppColors.pixelFontFallback,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.onTap,
    this.primary = false,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final VoidCallback? onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: Material(
        color: primary ? AppColors.panelAlt : AppColors.panel,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: primary ? accent.withValues(alpha: 0.75) : AppColors.border,
                width: 2,
              ),
              boxShadow: const [
                BoxShadow(color: Color(0x99000000), offset: Offset(0, 4), blurRadius: 0),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: accent.withValues(alpha: 0.7), width: 1.5),
                  ),
                  child: Icon(icon, color: accent, size: 24),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: primary ? accent : AppColors.text,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.4,
                          fontFamilyFallback: AppColors.pixelFontFallback,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(Icons.chevron_right_rounded, color: accent.withValues(alpha: 0.85)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
