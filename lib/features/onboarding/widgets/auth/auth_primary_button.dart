import 'package:flutter/material.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';

/// Ink pill used across the auth flow — a thin wrapper over [DsButton] so
/// auth reads exactly like the rest of the app.
class AuthPrimaryButton extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final button = DsButton(
      label,
      icon: icon,
      loading: loading,
      expand: true,
      onTap: enabled ? onPressed : null,
    );
    if (semanticsLabel == null) return button;
    return Semantics(
      label: semanticsLabel,
      button: true,
      enabled: enabled && onPressed != null && !loading,
      excludeSemantics: true,
      onTap: enabled && !loading ? onPressed : null,
      child: button,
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
    );
  }
}
