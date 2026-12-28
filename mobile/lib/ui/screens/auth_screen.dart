import '../kit/evolve_spinner.dart';
import '../../core/fonts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:evolve_legal/evolve_legal.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme.dart';
import '../kit/evolve_header.dart';
import '../kit/evolve_toast.dart';
import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';
import '../../core/haptics.dart';
import '../../i18n/translations.g.dart';

enum AuthMode { login, signup }

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen>
    with SingleTickerProviderStateMixin {
  AuthMode _mode = AuthMode.login;

  /// The one message AuthNotifier leaves on `AuthState.error` that is NOT a
  /// failure: signUp returns true and parks the "confirm your registration"
  /// notice there. Every other write to `error` accompanies a false return, so
  /// the returned bool — not the translated text — is what tells the two apart.
  /// Held here so the banner can skip the notice it already showed as a toast.
  String? _notice;

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOut,
    );
    _slideAnimation =
        Tween<Offset>(begin: const Offset(0, 0.1), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _animationController,
            curve: Curves.easeOutCubic,
          ),
        );
    _animationController.forward();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _animationController.dispose();
    super.dispose();
  }

  void _toggleMode() {
    setState(() {
      _mode = _mode == AuthMode.login ? AuthMode.signup : AuthMode.login;
    });
    ref.hapticLight();
    _animationController.reset();
    _animationController.forward();
  }

  Future<void> _handleSubmit() async {
    if (_formKey.currentState?.validate() ?? false) {
      bool success;
      final hapticsEnabled = ref.read(settingsProvider).hapticFeedback;
      setState(() => _notice = null);
      if (_mode == AuthMode.login) {
        success = await ref
            .read(authProvider.notifier)
            .login(_emailController.text, _passwordController.text);
      } else {
        success = await ref
            .read(authProvider.notifier)
            .signUp(_emailController.text, _passwordController.text);
        // signup potrebbe richiedere conferma email
        if (success && mounted) {
          final notice = ref.read(authProvider).error;
          if (notice != null) {
            setState(() => _notice = notice);
            showEvolveToast(
              context,
              message: notice,
              kind: EvolveToastKind.success,
            );
          }
        }
      }

      if (success) {
        AppHaptics.mediumImpactWithFlag(hapticsEnabled);
      } else if (mounted) {
        ref.hapticError();
      }
    } else {
      ref.hapticHeavy();
    }
  }

  Future<void> _handleForgotPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      showEvolveToast(context, message: context.t.auth.resetPasswordPrompt);
      return;
    }
    ref.hapticLight();
    final success = await ref.read(authProvider.notifier).resetPassword(email);
    if (mounted) {
      showEvolveToast(
        context,
        message: success
            ? context.t.auth.passwordResetEmailSent
            : ref.read(authProvider).error ?? context.t.common.status.error,
        kind: success ? EvolveToastKind.success : EvolveToastKind.error,
      );
    }
  }

  Future<void> _handlePrivateMode() async {
    ref.hapticMedium();
    await ref.read(authProvider.notifier).startPrivateMode();
  }

  /// The site publishes each language from its own directory, so legal links
  /// follow the app's language — an App Review engineer on an English device
  /// must not land in an Italian privacy policy.
  String get _lang => LocaleSettings.currentLocale.languageCode;

  Future<void> _openUrl(Uri url) async {
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        showEvolveToast(
          context,
          message: context.t.common.unableToOpenTheLink,
          kind: EvolveToastKind.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final primaryColor = Theme.of(context).colorScheme.primary;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final isCompact = screenHeight < 780;

    final logoSize = isCompact ? 60.0 : 100.0;
    final titleSize = isCompact ? 22.0 : 28.0;
    final mottoSize = isCompact ? 12.0 : 14.0;
    return Scaffold(
      backgroundColor: context.appColors.background,
      body: Stack(
        children: [
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: isCompact ? 8 : 24,
                ),
                child: FadeTransition(
                  opacity: _fadeAnimation,
                  child: SlideTransition(
                    position: _slideAnimation,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(height: isCompact ? 4 : 20),
                        if (context.appColors.isClassic)
                          // Logo/Header
                          Column(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(24),
                                child: Image.asset(
                                  'assets/images/logo Background Removed.png',
                                  height: logoSize,
                                  width: logoSize,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              SizedBox(height: isCompact ? 6 : 16),
                              Text(
                                'EVOLVE',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  color: context.appColors.foreground,
                                  fontSize: titleSize,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 2.0,
                                ),
                              ),
                              SizedBox(height: isCompact ? 4 : 8),
                              if (_mode == AuthMode.login)
                                Text(
                                  context.t.auth.loginMotto,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: kSerifFontFamily,
                                    fontFamilyFallback: kSerifFontFallback,
                                    color: context.appColors.mutedForeground
                                        .withValues(alpha: 0.9),
                                    fontSize: isCompact ? 15 : 17,
                                    fontWeight: FontWeight.w600,
                                    fontStyle: FontStyle.italic,
                                    height: 1.35,
                                  ),
                                )
                              else
                                Text(
                                  context.t.auth.tagline,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    color: context.appColors.mutedForeground,
                                    fontSize: mottoSize,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                            ],
                          )
                        else ...[
                          EvolveBanner(height: isCompact ? 72 : 98),
                          SizedBox(height: isCompact ? 12 : 20),
                          Text(
                            _mode == AuthMode.login
                                ? context.t.auth.loginMotto
                                : context.t.auth.tagline,
                            style: TextStyle(
                              color: context.appColors.foreground,
                              fontSize: isCompact ? 17 : 20,
                              fontWeight: FontWeight.w500,
                              letterSpacing: -.5,
                              height: 1.3,
                            ),
                          ),
                        ],
                        SizedBox(height: isCompact ? 12 : 32),

                        // Form
                        Form(
                          key: _formKey,
                          child: Column(
                            children: [
                              _buildTextField(
                                controller: _emailController,
                                label: context.t.common.email,
                                icon: LucideIcons.mail,
                                keyboardType: TextInputType.emailAddress,
                                validator: (value) {
                                  if (value == null || value.trim().isEmpty) {
                                    return context.t.auth.errors.enterEmail;
                                  }
                                  if (!value.contains('@') ||
                                      !value.contains('.')) {
                                    return context.t.auth.errors.invalidEmail;
                                  }
                                  return null;
                                },
                              ),
                              SizedBox(height: isCompact ? 6 : 12),
                              _buildTextField(
                                controller: _passwordController,
                                label: context.t.auth.password,
                                icon: LucideIcons.lock,
                                isPassword: true,
                                validator: (value) {
                                  if (value == null || value.isEmpty) {
                                    return context.t.auth.errors.enterPassword;
                                  }
                                  if (value.length < 6) {
                                    return context.t.auth.errors.minSixChars;
                                  }
                                  return null;
                                },
                              ),
                              if (_mode == AuthMode.login)
                                Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: TextButton(
                                    onPressed: _handleForgotPassword,
                                    child: Text(
                                      context.t.auth.forgotPassword,
                                      style: TextStyle(
                                        color:
                                            context.appColors.mutedForeground,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              // Error banner da Supabase
                              Builder(
                                builder: (context) {
                                  final error = ref.watch(authProvider).error;
                                  if (error == null || error == _notice) {
                                    return const SizedBox.shrink();
                                  }
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: context.appColors.destructive
                                            .withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: context.appColors.destructive
                                              .withValues(alpha: 0.3),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            LucideIcons.circleAlert,
                                            size: 16,
                                            color:
                                                context.appColors.destructive,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              error,
                                              style: TextStyle(
                                                color: context
                                                    .appColors
                                                    .destructive,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                              SizedBox(height: isCompact ? 10 : 24),
                              _buildSubmitButton(authState.isLoading),
                            ],
                          ),
                        ),

                        SizedBox(height: isCompact ? 10 : 24),

                        // OR Divider
                        Row(
                          children: [
                            Expanded(
                              child: Divider(
                                color: context.appColors.border,
                                thickness: 1,
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: Text(
                                context.t.auth.or,
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  color: context.appColors.mutedForeground
                                      .withValues(alpha: 0.5),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 1.5,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Divider(
                                color: context.appColors.border,
                                thickness: 1,
                              ),
                            ),
                          ],
                        ),

                        SizedBox(height: isCompact ? 10 : 24),

                        // Social Logins
                        //
                        // Apple's own button widget, not our chrome: Guideline 4
                        // requires the real Apple mark, and we previously drew
                        // LucideIcons.apple -- a generic outlined fruit that is
                        // not Apple's logo at all. The widget also owns the
                        // label sizing, icon proportions and padding that the
                        // HIG prescribes, so don't reimplement it.
                        SignInWithAppleButton(
                          text: context.t.auth.continueWithApple,
                          height: isCompact ? 46 : 52,
                          borderRadius: BorderRadius.circular(18),
                          // The style enum is black/white only and is NOT
                          // theme-reactive, so pick it from our theme: the HIG
                          // wants a white button on dark backgrounds and a
                          // black one on light.
                          style: Theme.of(context).brightness == Brightness.dark
                              ? SignInWithAppleButtonStyle.white
                              : SignInWithAppleButtonStyle.black,
                          onPressed: () async {
                            final hapticsEnabled = ref
                                .read(settingsProvider)
                                .hapticFeedback;
                            final success = await ref
                                .read(authProvider.notifier)
                                .signInWithApple();
                            if (success) {
                              AppHaptics.mediumImpactWithFlag(hapticsEnabled);
                            }
                          },
                        ),
                        SizedBox(height: isCompact ? 6 : 10),
                        _buildSocialButton(
                          label: context.t.auth.continueWithGoogle,
                          imageAsset: 'assets/images/google_logo.png',
                          onPressed: () async {
                            final hapticsEnabled = ref
                                .read(settingsProvider)
                                .hapticFeedback;
                            final success = await ref
                                .read(authProvider.notifier)
                                .signInWithGoogle();
                            if (success) {
                              AppHaptics.mediumImpactWithFlag(hapticsEnabled);
                            }
                          },
                        ),

                        SizedBox(height: isCompact ? 6 : 10),
                        // "Continue without an account", not the old "Continue
                        // privately on this iPhone". The old label named the
                        // privacy benefit but never the thing App Review looks
                        // for, so a reviewer scanning this screen for a way in
                        // without registering did not recognise it as one —
                        // which is how Guideline 5.1.1(v) came to be cited.
                        // The primary no-account path is now the chooser at
                        // '/choose'; this stays as the escape hatch for anyone
                        // who has already navigated into sign-in.
                        _buildSocialButton(
                          key: const Key('auth_continue_without_account'),
                          label: context.t.auth.continueWithoutAccount,
                          onPressed: _handlePrivateMode,
                        ),

                        SizedBox(height: isCompact ? 10 : 24),

                        // Toggle Mode
                        Wrap(
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          alignment: WrapAlignment.center,
                          children: [
                            Text(
                              _mode == AuthMode.login
                                  ? context.t.auth.noAccount
                                  : context.t.auth.haveAccount,
                              style: TextStyle(
                                color: context.appColors.mutedForeground,
                                fontSize: isCompact ? 12 : 14,
                              ),
                            ),
                            TextButton(
                              onPressed: _toggleMode,
                              child: Text(
                                _mode == AuthMode.login
                                    ? context.t.auth.register
                                    : context.t.auth.signIn,
                                style: TextStyle(
                                  color: primaryColor,
                                  fontWeight: FontWeight.w700,
                                  fontSize: isCompact ? 12 : 14,
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: isCompact ? 2 : 8),
                        // Legal Links
                        Wrap(
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          alignment: WrapAlignment.center,
                          children: [
                            TextButton(
                              onPressed: () =>
                                  _openUrl(LegalUrls.privacy(_lang)),
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.symmetric(
                                  horizontal: isCompact ? 4 : 8,
                                  vertical: 2,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(
                                context.t.auth.readPrivacyPolicy,
                                style: TextStyle(
                                  color: context.appColors.mutedForeground,
                                  fontSize: isCompact ? 10 : 12,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                            Text(
                              '•',
                              style: TextStyle(
                                color: context.appColors.mutedForeground,
                                fontSize: isCompact ? 10 : 12,
                              ),
                            ),
                            TextButton(
                              // Was pointing at privacy.html — the same URL as
                              // the link beside it. A "Terms of Service" link
                              // that opens the privacy policy is not a
                              // functional Terms link (Guideline 3.1.2).
                              onPressed: () => _openUrl(LegalUrls.terms(_lang)),
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.symmetric(
                                  horizontal: isCompact ? 4 : 8,
                                  vertical: 2,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(
                                context.t.auth.termsOfService,
                                style: TextStyle(
                                  color: context.appColors.mutedForeground,
                                  fontSize: isCompact ? 10 : 12,
                                  decoration: TextDecoration.underline,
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
            ),
          ),

          if (authState.isLoading)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: 0.5),
                child: Center(
                  child: EvolveSpinner(color: context.appColors.foreground),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool isPassword = false,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: context.appColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: context.appColors.border.withValues(alpha: 0.5),
        ),
      ),
      child: TextFormField(
        controller: controller,
        obscureText: isPassword,
        keyboardType: keyboardType,
        validator: validator,
        style: TextStyle(color: context.appColors.foreground, fontSize: 15),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(
            color: context.appColors.mutedForeground,
            fontSize: 14,
          ),
          prefixIcon: Icon(
            icon,
            size: 18,
            color: context.appColors.mutedForeground,
          ),
          border: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 10,
          ), // Reduced from 12
          floatingLabelBehavior: FloatingLabelBehavior.auto,
        ),
      ),
    );
  }

  Widget _buildSubmitButton(bool isLoading) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final isCompact = MediaQuery.sizeOf(context).height < 780;

    return GestureDetector(
      onTap: isLoading ? null : _handleSubmit,
      child: Container(
        width: double.infinity,
        constraints: BoxConstraints(minHeight: isCompact ? 46 : 52),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: primaryColor,
          borderRadius: BorderRadius.circular(
            context.appColors.isClassic ? 14 : 28,
          ),
        ),
        child: Center(
          child: isLoading
              ? SizedBox(
                  width: 24,
                  height: 24,
                  child: EvolveSpinner(color: foregroundOn(primaryColor)),
                )
              : Text(
                  _mode == AuthMode.login
                      ? context.t.auth.signIn
                      : context.t.auth.createAccount,
                  style: TextStyle(
                    color: foregroundOn(primaryColor),
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildSocialButton({
    Key? key,
    required String label,
    IconData? icon,
    required VoidCallback onPressed,
    String? imageAsset,
  }) {
    final isCompact = MediaQuery.sizeOf(context).height < 780;

    return InkWell(
      key: key,
      onTap: onPressed,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: double.infinity,
        constraints: BoxConstraints(minHeight: isCompact ? 46 : 52),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: context.appColors.card,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (imageAsset != null) ...[
              Image.asset(imageAsset, width: 24, height: 24),
              const SizedBox(width: 14),
            ] else if (icon != null) ...[
              Icon(icon, size: 20, color: context.appColors.foreground),
              const SizedBox(width: 14),
            ],
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Inter',
                  color: context.appColors.foreground,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
