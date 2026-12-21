import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import 'core/app_theme.dart';
import 'core/error_text.dart';
import 'core/pixel_ui.dart';
import 'screens/auth_screen.dart';
import 'screens/main_menu_screen.dart';
import 'services/auth_service.dart';

/// Root widget of PIXEL BLADES.
class PixelBladesApp extends StatelessWidget {
  const PixelBladesApp({
    super.key,
    this.initializationError,
    this.authService,
  });

  /// Set when `Firebase.initializeApp` failed (missing platform options,
  /// offline first start, misconfigured project, ...).
  final Object? initializationError;

  /// Injectable for tests; production uses [FirebaseAuth.instance].
  final AuthService? authService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pixel Blades',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: initializationError != null
          ? StartupErrorScreen(error: initializationError!)
          : AuthGate(authService: authService),
    );
  }
}

/// Switches between the login/create-account screen and the main menu based
/// on the Firebase Authentication session.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key, this.authService});

  final AuthService? authService;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final AuthService _auth = widget.authService ?? AuthService();
  StreamSubscription<User?>? _subscription;
  User? _user;
  bool _loaded = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  void _listen() {
    _subscription?.cancel();
    _subscription = _auth.authStateChanges().listen(
      (user) {
        if (!mounted) return;
        setState(() {
          _user = user;
          _loaded = true;
          _error = null;
        });
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() {
          _loaded = true;
          _error = describeFirestoreError(error);
        });
      },
    );
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return StartupErrorScreen(
        error: _error!,
        title: 'SIGN-IN SERVICE UNAVAILABLE',
        onRetry: () {
          setState(() {
            _error = null;
            _loaded = false;
          });
          _listen();
        },
      );
    }
    if (!_loaded) {
      return const Scaffold(
        body: ArenaBackdrop(
          child: PixelLoading(message: 'CONNECTING TO FIREBASE'),
        ),
      );
    }
    final user = _user;
    if (user == null) {
      return AuthScreen(authService: _auth);
    }
    return MainMenuScreen(
      key: ValueKey<String>(user.uid),
      uid: user.uid,
      authService: _auth,
    );
  }
}

/// Full-screen explanation shown when Firebase cannot be initialised (for
/// example on an unsupported platform or with a missing configuration).
class StartupErrorScreen extends StatelessWidget {
  const StartupErrorScreen({
    super.key,
    required this.error,
    this.title = 'FIREBASE COULD NOT START',
    this.onRetry,
  });

  final Object error;
  final String title;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ArenaBackdrop(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const GameWordmark(fontSize: 34),
                    const SizedBox(height: 18),
                    PixelPanel(
                      borderColor: AppColors.crimson,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Icon(
                            Icons.local_fire_department_outlined,
                            color: AppColors.crimson,
                            size: 38,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.4,
                              fontFamilyFallback: AppColors.pixelFontFallback,
                            ),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'PIXEL BLADES needs a working Firebase project for accounts and '
                            'profiles. Check FIREBASE_SETUP.md and the items below:',
                            style: TextStyle(color: AppColors.muted, height: 1.45, fontSize: 13),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            '• Firebase options exist for this platform in lib/firebase_options.dart\n'
                            '• Email/Password sign-in is enabled in Firebase Authentication\n'
                            '• A Firestore database exists and the rules/indexes are deployed\n'
                            '• On first web start the device can download the Firebase JS SDK',
                            style: TextStyle(color: AppColors.muted, height: 1.5, fontSize: 12.5),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.bgDeep,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: AppColors.border, width: 1.2),
                            ),
                            child: Text(
                              '$error',
                              style: const TextStyle(
                                color: Color(0xFFFFC2C2),
                                fontSize: 12,
                                height: 1.4,
                                fontFamilyFallback: AppColors.pixelFontFallback,
                              ),
                            ),
                          ),
                          if (onRetry != null) ...[
                            const SizedBox(height: 16),
                            PixelButton(
                              label: 'TRY AGAIN',
                              icon: Icons.refresh_rounded,
                              style: PixelButtonStyle.primary,
                              expand: true,
                              onPressed: onRetry,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
