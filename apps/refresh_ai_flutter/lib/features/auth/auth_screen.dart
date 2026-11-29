import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/app/app_providers.dart';
import 'package:refresh_ai_flutter/core/config/app_config.dart';
import 'package:refresh_ai_flutter/core/widgets/backend_url_dialog.dart';
import 'package:refresh_ai_flutter/core/widgets/connection_banner.dart';
import 'package:refresh_ai_flutter/core/widgets/refresh_brand_mark.dart';
import 'package:refresh_ai_flutter/core/widgets/refresh_card.dart';
import 'package:refresh_ai_flutter/features/auth/auth_models.dart';
import 'package:refresh_ai_flutter/theme/app_colors.dart';
import 'package:refresh_ai_flutter/theme/app_spacing.dart';
import 'package:refresh_ai_flutter/theme/app_typography.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  bool _isSignUp = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final auth = ref.read(authControllerProvider.notifier);
    if (_isSignUp) {
      await auth.signUp(
        email: _emailCtrl.text.trim(),
        password: _passwordCtrl.text,
        displayName: _nameCtrl.text.trim(),
      );
    } else {
      await auth.signIn(
        email: _emailCtrl.text.trim(),
        password: _passwordCtrl.text,
      );
    }
  }

  Future<void> _resetPassword() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter your email address first to reset your password.')),
      );
      return;
    }
    await ref.read(authControllerProvider.notifier).sendPasswordReset(email);
  }

  Future<void> _openEndpointDialog() async {
    final currentUrl = ref.read(backendEndpointProvider);
    await showDialog<void>(
      context: context,
      builder: (_) => BackendEndpointDialog(
        initialUrl: currentUrl,
        showLoopbackHint: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = RefreshAiPalette.of(context);
    final authState = ref.watch(authControllerProvider);
    final health = ref.watch(backendHealthControllerProvider);
    final firebaseMissing = authState.status == AuthStatus.firebaseNotConfigured;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: <Widget>[
            ConnectionBanner(
              status: health,
              onRetry: () =>
                  ref.read(backendHealthControllerProvider.notifier).checkHealth(),
              onConfigureEndpoint:
                  AppConfig.allowCustomEndpointEditing ? _openEndpointDialog : null,
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.s24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Center(
                          child: Column(
                            children: <Widget>[
                              const RefreshAiBrandMark(size: 64),
                              const SizedBox(height: AppSpacing.s16),
                              Text(
                                AppConfig.appName,
                                style: AppTypography.displayTitle.copyWith(
                                  color: palette.textPrimary,
                                  letterSpacing: 1.4,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.s4),
                              Text(
                                AppConfig.tagline,
                                textAlign: TextAlign.center,
                                style: AppTypography.caption.copyWith(
                                  color: palette.accent,
                                  letterSpacing: 1.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.s24),
                        if (firebaseMissing)
                          Padding(
                            padding: const EdgeInsets.only(bottom: AppSpacing.s16),
                            child: RefreshSurfaceCard(
                              borderColor: palette.warning.withValues(alpha: 0.5),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Row(
                                    children: <Widget>[
                                      Icon(Icons.info_outline_rounded,
                                          size: 18, color: palette.warning),
                                      const SizedBox(width: AppSpacing.s8),
                                      Expanded(
                                        child: Text(
                                          'Firebase Configuration Required',
                                          style: AppTypography.sectionHeading.copyWith(
                                            fontSize: 14,
                                            color: palette.textPrimary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: AppSpacing.s8),
                                  Text(
                                    'Add android/app/google-services.json for Android or pass FIREBASE_API_KEY, FIREBASE_APP_ID, FIREBASE_MESSAGING_SENDER_ID, and FIREBASE_PROJECT_ID via --dart-define for Web.',
                                    style: AppTypography.label.copyWith(
                                      color: palette.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        RefreshSurfaceCard(
                          padding: const EdgeInsets.all(AppSpacing.s20),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Text(
                                  _isSignUp ? 'Create Account' : 'Sign In',
                                  style: AppTypography.screenTitle.copyWith(
                                    color: palette.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.s4),
                                Text(
                                  _isSignUp
                                      ? 'Your conversations and memories stay scoped to your Firebase identity.'
                                      : 'Access your conversations, memory vault, and preferences.',
                                  style: AppTypography.label.copyWith(
                                    color: palette.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.s20),
                                if (_isSignUp) ...<Widget>[
                                  TextFormField(
                                    controller: _nameCtrl,
                                    textInputAction: TextInputAction.next,
                                    decoration: const InputDecoration(
                                      labelText: 'Display Name (optional)',
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.s12),
                                ],
                                TextFormField(
                                  controller: _emailCtrl,
                                  keyboardType: TextInputType.emailAddress,
                                  textInputAction: TextInputAction.next,
                                  validator: (v) {
                                    final s = (v ?? '').trim();
                                    if (s.isEmpty || !s.contains('@')) {
                                      return 'Enter a valid email address.';
                                    }
                                    return null;
                                  },
                                  decoration: const InputDecoration(
                                    labelText: 'Email',
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.s12),
                                TextFormField(
                                  controller: _passwordCtrl,
                                  obscureText: _obscurePassword,
                                  textInputAction: TextInputAction.done,
                                  onFieldSubmitted: (_) => _submit(),
                                  validator: (v) {
                                    if ((v ?? '').length < 6) {
                                      return 'Password must be at least 6 characters.';
                                    }
                                    return null;
                                  },
                                  decoration: InputDecoration(
                                    labelText: 'Password',
                                    suffixIcon: IconButton(
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                      ),
                                      onPressed: () => setState(
                                        () => _obscurePassword = !_obscurePassword,
                                      ),
                                    ),
                                  ),
                                ),
                                if (authState.errorMessage != null) ...<Widget>[
                                  const SizedBox(height: AppSpacing.s12),
                                  Text(
                                    authState.errorMessage!,
                                    style: AppTypography.label.copyWith(
                                      color: palette.danger,
                                    ),
                                  ),
                                ],
                                if (authState.infoMessage != null) ...<Widget>[
                                  const SizedBox(height: AppSpacing.s12),
                                  Text(
                                    authState.infoMessage!,
                                    style: AppTypography.label.copyWith(
                                      color: palette.success,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: AppSpacing.s16),
                                FilledButton(
                                  onPressed: (authState.busy || firebaseMissing)
                                      ? null
                                      : _submit,
                                  child: authState.busy
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : Text(_isSignUp ? 'Create Account' : 'Sign In'),
                                ),
                                if (authState.firebaseEmail != null &&
                                    !authState.isAuthenticated &&
                                    !firebaseMissing) ...<Widget>[
                                  const SizedBox(height: AppSpacing.s8),
                                  OutlinedButton(
                                    onPressed: authState.busy
                                        ? null
                                        : () => ref
                                            .read(authControllerProvider.notifier)
                                            .retryBackendSync(),
                                    child: const Text('Retry Backend Sync'),
                                  ),
                                ],
                                const SizedBox(height: AppSpacing.s12),
                                Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  children: <Widget>[
                                    TextButton(
                                      onPressed: authState.busy
                                          ? null
                                          : () => setState(() => _isSignUp = !_isSignUp),
                                      child: Text(
                                        _isSignUp
                                            ? 'Already have an account? Sign In'
                                            : 'Need an account? Sign Up',
                                      ),
                                    ),
                                    if (!_isSignUp)
                                      TextButton(
                                        onPressed: (authState.busy || firebaseMissing)
                                            ? null
                                            : _resetPassword,
                                        child: const Text('Forgot Password?'),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (AppConfig.allowCustomEndpointEditing) ...<Widget>[
                          const SizedBox(height: AppSpacing.s12),
                          TextButton.icon(
                            onPressed: _openEndpointDialog,
                            icon: const Icon(Icons.dns_outlined, size: 16),
                            label: Text(
                              'Backend: ${ref.watch(backendEndpointProvider)}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
