import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_theme.dart';
import '../core/pixel_ui.dart';
import '../services/auth_service.dart';

/// Email/password login and account creation screen.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, this.authService});

  final AuthService? authService;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  late final AuthService _auth = widget.authService ?? AuthService();

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _username = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirm = TextEditingController();

  bool _registerMode = false;
  bool _loading = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _username.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _switchMode(bool register) {
    if (_registerMode == register || _loading) return;
    setState(() {
      _registerMode = register;
      _error = null;
    });
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (_loading) return;
    setState(() => _error = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _loading = true);
    try {
      if (_registerMode) {
        await _auth.register(
          email: _email.text,
          username: _username.text,
          password: _password.text,
        );
      } else {
        await _auth.signIn(email: _email.text, password: _password.text);
      }
      // AuthGate listens to authStateChanges and swaps this screen out.
    } catch (error) {
      if (mounted) {
        setState(() => _error = describeAuthError(error));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ArenaBackdrop(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const GameWordmark(fontSize: 38),
                    const SizedBox(height: 22),
                    PixelPanel(
                      padding: const EdgeInsets.all(20),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _ModeSwitch(
                              registerMode: _registerMode,
                              onChanged: _switchMode,
                            ),
                            const SizedBox(height: 18),
                            TextFormField(
                              controller: _email,
                              enabled: !_loading,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autocorrect: false,
                              autofillHints: const [AutofillHints.email],
                              validator: AuthValidators.email,
                              decoration: const InputDecoration(
                                labelText: 'Email',
                                hintText: 'fighter@example.com',
                                prefixIcon: Icon(Icons.alternate_email_rounded),
                              ),
                            ),
                            if (_registerMode) ...[
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _username,
                                enabled: !_loading,
                                textInputAction: TextInputAction.next,
                                maxLength: 20,
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(
                                    RegExp(r'[A-Za-z0-9_ ]'),
                                  ),
                                ],
                                validator: AuthValidators.username,
                                decoration: const InputDecoration(
                                  labelText: 'Fighter name',
                                  hintText: '3–20 letters, numbers, _ or space',
                                  prefixIcon: Icon(Icons.badge_outlined),
                                  counterText: '',
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _password,
                              enabled: !_loading,
                              obscureText: _obscure,
                              textInputAction: _registerMode
                                  ? TextInputAction.next
                                  : TextInputAction.done,
                              autofillHints: _registerMode
                                  ? const [AutofillHints.newPassword]
                                  : const [AutofillHints.password],
                              validator: AuthValidators.password,
                              onFieldSubmitted:
                                  _registerMode ? null : (_) => _submit(),
                              decoration: InputDecoration(
                                labelText: 'Password',
                                hintText: 'At least 8 characters, letters + numbers',
                                prefixIcon: const Icon(Icons.lock_outline_rounded),
                                suffixIcon: IconButton(
                                  tooltip: _obscure ? 'Show password' : 'Hide password',
                                  onPressed: () => setState(() => _obscure = !_obscure),
                                  icon: Icon(
                                    _obscure
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                ),
                              ),
                            ),
                            if (_registerMode) ...[
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _confirm,
                                enabled: !_loading,
                                obscureText: _obscure,
                                textInputAction: TextInputAction.done,
                                validator: (value) => AuthValidators.confirmPassword(
                                  value,
                                  _password.text,
                                ),
                                onFieldSubmitted: (_) => _submit(),
                                decoration: const InputDecoration(
                                  labelText: 'Confirm password',
                                  prefixIcon: Icon(Icons.lock_reset_rounded),
                                ),
                              ),
                            ],
                            if (_error != null) ...[
                              const SizedBox(height: 14),
                              _ErrorBanner(message: _error!),
                            ],
                            const SizedBox(height: 18),
                            PixelButton(
                              label: _registerMode ? 'CREATE ACCOUNT' : 'LOG IN',
                              icon: _registerMode
                                  ? Icons.person_add_alt_1_rounded
                                  : Icons.login_rounded,
                              style: PixelButtonStyle.primary,
                              expand: true,
                              loading: _loading,
                              onPressed: _submit,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Accounts are secured by Firebase Authentication.\n'
                      'Passwords are never stored in the app database.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.5),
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

class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.registerMode, required this.onChanged});

  final bool registerMode;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.bgDeep,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.border, width: 2),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ModeTab(
              label: 'LOG IN',
              selected: !registerMode,
              onTap: () => onChanged(false),
            ),
          ),
          Expanded(
            child: _ModeTab(
              label: 'CREATE ACCOUNT',
              selected: registerMode,
              onTap: () => onChanged(true),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.gold : Colors.transparent,
        borderRadius: BorderRadius.circular(3),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(3),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? AppColors.bg : AppColors.muted,
                fontWeight: FontWeight.w900,
                fontSize: 12.5,
                letterSpacing: 0.9,
                fontFamilyFallback: AppColors.pixelFontFallback,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.crimson.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.crimson.withValues(alpha: 0.7), width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline_rounded, color: AppColors.crimson, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: Color(0xFFFFC2C2), height: 1.35, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
