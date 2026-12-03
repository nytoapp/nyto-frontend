import 'package:flutter/material.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_flow_state.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_header.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/facebook_logo_mark.dart';
import 'package:nyto_app/features/onboarding/widgets/google_g_logo.dart';

enum AuthSocialVariant { facebook, google, apple }

/// Full-width provider button: white with a hairline border, or black for
/// Apple (per Apple's guidelines). Logo sits left, label centred.
class AuthSocialButton extends StatelessWidget {
  const AuthSocialButton({
    super.key,
    required this.variant,
    required this.onPressed,
    this.loading = false,
    this.enabled = true,
  });

  final AuthSocialVariant variant;
  final VoidCallback? onPressed;
  final bool loading;
  final bool enabled;

  String get _provider => switch (variant) {
        AuthSocialVariant.facebook => 'Facebook',
        AuthSocialVariant.google => 'Google',
        AuthSocialVariant.apple => 'Apple',
      };

  bool get _dark => variant == AuthSocialVariant.apple;

  @override
  Widget build(BuildContext context) {
    final active = enabled && !loading && onPressed != null;
    final fg = _dark ? Colors.white : NytoColors.headline;

    return Semantics(
      button: true,
      enabled: active,
      label: 'Continue with $_provider',
      excludeSemantics: true,
      onTap: active ? onPressed : null,
      child: NytoPressable(
        onTap: active ? onPressed : null,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 160),
          opacity: active || loading ? 1 : 0.5,
          child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: BoxDecoration(
              color: _dark ? Colors.black : NytoColors.surfaceElevated,
              borderRadius: BorderRadius.circular(NytoRadius.pill),
              border: _dark ? null : Border.all(color: NytoColors.borderStrong),
            ),
            child: Row(
              children: [
                SizedBox(width: 24, height: 24, child: Center(child: _logo())),
                Expanded(
                  child: Text(
                    loading ? 'Signing you in…' : 'Continue with $_provider',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: NytoText.button.copyWith(fontSize: 15, color: fg),
                  ),
                ),
                const SizedBox(width: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _logo() {
    if (loading) {
      return SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: _dark ? Colors.white : NytoColors.headline,
        ),
      );
    }
    return switch (variant) {
      AuthSocialVariant.facebook => const FacebookLogoMark(size: 22),
      AuthSocialVariant.google => const GoogleGLogo(size: 20),
      AuthSocialVariant.apple =>
        const AppleLogoMark(size: 20, color: Colors.white),
    };
  }
}

/// Hairline — "or" — hairline.
class AuthDivider extends StatelessWidget {
  const AuthDivider({super.key, this.label = 'or'});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(child: NytoDivider()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: NytoSpace.md),
          child: Text(label, style: NytoText.caption),
        ),
        const Expanded(child: NytoDivider()),
      ],
    );
  }
}

/// Plain legal line. Rendered as text, not links, until the Terms and
/// Privacy pages exist — a link that goes nowhere breaks trust.
class AuthLegalFooter extends StatelessWidget {
  const AuthLegalFooter({super.key, this.onTermsTap});

  final VoidCallback? onTermsTap;

  @override
  Widget build(BuildContext context) {
    final strong = NytoText.caption.copyWith(color: NytoColors.subtext);
    return Text.rich(
      TextSpan(
        style: NytoText.caption.copyWith(height: 1.5),
        children: [
          const TextSpan(text: 'By continuing you agree to NYTO’s '),
          TextSpan(text: 'Terms', style: strong),
          const TextSpan(text: ' and '),
          TextSpan(text: 'Privacy Policy', style: strong),
          const TextSpan(text: '. We never post without asking.'),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}

/// Auth errors are the server's words, shown verbatim.
class AuthErrorBanner extends StatelessWidget {
  const AuthErrorBanner({super.key, required this.message, this.onDismiss});

  final String message;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    return NytoErrorBanner(message: message, onDismiss: onDismiss);
  }
}

AuthSocialVariant socialVariant(AuthProviderKind kind) {
  switch (kind) {
    case AuthProviderKind.facebook:
      return AuthSocialVariant.facebook;
    case AuthProviderKind.google:
      return AuthSocialVariant.google;
    case AuthProviderKind.apple:
      return AuthSocialVariant.apple;
    case AuthProviderKind.phone:
      return AuthSocialVariant.google;
  }
}
