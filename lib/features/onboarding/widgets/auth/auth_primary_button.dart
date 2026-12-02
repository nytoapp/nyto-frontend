import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nyto_app/core/theme/app_theme.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_tokens.dart';

class AuthPrimaryButton extends StatefulWidget {
  const AuthPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.enabled = true,
    this.semanticsLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final bool enabled;
  final String? semanticsLabel;

  @override
  State<AuthPrimaryButton> createState() => _AuthPrimaryButtonState();
}

class _AuthPrimaryButtonState extends State<AuthPrimaryButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final active =
        widget.enabled && !widget.loading && widget.onPressed != null;
    final scale = _pressed && active ? 0.985 : 1.0;

    return Semantics(
      button: true,
      enabled: active,
      label: widget.semanticsLabel ?? widget.label,
      child: GestureDetector(
        onTapDown: active ? (_) => setState(() => _pressed = true) : null,
        onTapUp: active ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: () => setState(() => _pressed = false),
        onTap: active ? widget.onPressed : null,
        child: AnimatedScale(
          scale: scale,
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 180),
            opacity: active ? 1 : 0.42,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                color: active
                    ? NytoColors.primaryCta
                    : NytoColors.surfaceSoft,
                border: active ? null : Border.all(color: NytoColors.border),
                boxShadow: active
                    ? [
                        BoxShadow(
                          color: NytoColors.primaryCta.withValues(alpha: 0.16),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ]
                    : null,
              ),
              child: Container(
                height: AuthTokens.primaryHeight,
                padding: const EdgeInsets.symmetric(
                  horizontal: AuthTokens.space20,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (widget.loading)
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: NytoColors.onPrimaryCta,
                        ),
                      )
                    else if (widget.icon != null)
                      Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                        child: Icon(
                          widget.icon,
                          size: 16,
                          color: active
                              ? NytoColors.onPrimaryCta
                              : NytoColors.muted,
                        ),
                      ),
                    if (widget.loading || widget.icon != null)
                      const SizedBox(width: AuthTokens.space12),
                    Text(
                      widget.label,
                      style: GoogleFonts.dmSans(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: active
                            ? NytoColors.onPrimaryCta
                            : NytoColors.muted,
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

class AuthFooterButton extends StatelessWidget {
  const AuthFooterButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.enabled = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return AuthPrimaryButton(
      label: label,
      onPressed: onPressed,
      loading: loading,
      enabled: enabled,
      icon: null,
    );
  }
}
