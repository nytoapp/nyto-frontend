import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_controller.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_flow_state.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_header.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_primary_button.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_social_button.dart';

/// The auth hub: phone (or email) field with its own Continue, then the
/// social providers. Code entry is a separate stage.
class AuthChoicePanel extends StatefulWidget {
  const AuthChoicePanel({
    super.key,
    required this.auth,
    required this.isIos,
    required this.onPickCountry,
    this.eyebrow = 'Create your account',
    this.title = 'Let’s make it yours',
    this.subtitle = 'Sign up with your number, email or an account you '
        'already use.',
  });

  final AuthController auth;
  final bool isIos;
  final VoidCallback onPickCountry;
  final String eyebrow;
  final String title;
  final String subtitle;

  @override
  State<AuthChoicePanel> createState() => _AuthChoicePanelState();
}

class _AuthChoicePanelState extends State<AuthChoicePanel> {
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  final FocusNode _phoneFocus = FocusNode();
  final FocusNode _emailFocus = FocusNode();

  AuthController get _auth => widget.auth;

  @override
  void initState() {
    super.initState();
    _phoneController = TextEditingController(text: _auth.phoneRaw);
    _emailController = TextEditingController(text: _auth.email);
    _phoneFocus.addListener(_onPhoneFocus);
    _emailFocus.addListener(_onEmailFocus);
  }

  void _onEmailFocus() {
    // Re-evaluate the "valid email" hint when the field is left.
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant AuthChoicePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync(_phoneController, _auth.phoneRaw);
    _sync(_emailController, _auth.email);
  }

  void _sync(TextEditingController controller, String value) {
    if (value == controller.text) return;
    controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  @override
  void dispose() {
    _phoneFocus.removeListener(_onPhoneFocus);
    _emailFocus.removeListener(_onEmailFocus);
    _phoneFocus.dispose();
    _emailFocus.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  void _onPhoneFocus() {
    if (_phoneFocus.hasFocus) _auth.requestPhoneNumberHint();
  }

  void _switchChannel() {
    final next = _auth.channel == AuthChannel.phone
        ? AuthChannel.email
        : AuthChannel.phone;
    _auth.useChannel(next);
    Future.microtask(() {
      if (!mounted) return;
      (next == AuthChannel.email ? _emailFocus : _phoneFocus).requestFocus();
    });
  }

  void _submit() {
    if (_auth.canSubmitContact) _auth.sendCode();
  }

  @override
  Widget build(BuildContext context) {
    final state = _auth.state;
    final canInteract = state.canInteract;
    final sending = state.busy == AuthBusy.sendingCode;
    final exchanging = state.busy == AuthBusy.exchangingCredential
        ? state.exchangingProvider
        : null;
    final viaEmail = _auth.channel == AuthChannel.email;

    // Show the validation hint only once something has been typed.
    final String? validation = viaEmail
        ? (_auth.email.isNotEmpty &&
                !_auth.isEmailValid &&
                !_emailFocus.hasFocus
            ? 'Enter a valid email address.'
            : null)
        : _auth.phoneInput.error;
    final error = state.error ?? validation;

    // Google Sign-In has no iOS client ID in this build, so iOS offers Apple
    // in its place (as before).
    final providers = <AuthProviderKind>[
      widget.isIos ? AuthProviderKind.apple : AuthProviderKind.google,
      AuthProviderKind.facebook,
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: NytoSpace.lg),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      physics: const ClampingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AuthEditorialHeader(
            eyebrow: widget.eyebrow,
            title: widget.title,
            subtitle: widget.subtitle,
          ),
          const SizedBox(height: NytoSpace.xl),
          NytoReveal(
            index: 2,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              switchInCurve: Curves.easeOutCubic,
              child: viaEmail
                  ? _EmailField(
                      key: const ValueKey('email'),
                      controller: _emailController,
                      focusNode: _emailFocus,
                      enabled: canInteract,
                      onChanged: _auth.setEmail,
                      onSubmit: _submit,
                    )
                  : AutofillGroup(
                      key: const ValueKey('phone'),
                      child: Row(
                        children: [
                          _CountryButton(
                            country: _auth.country,
                            enabled: canInteract,
                            onTap: widget.onPickCountry,
                          ),
                          const SizedBox(width: NytoSpace.xs),
                          Expanded(
                            child: _PhoneField(
                              controller: _phoneController,
                              focusNode: _phoneFocus,
                              maxLen: _auth.country.maxLen,
                              enabled: canInteract,
                              onChanged: _auth.setPhone,
                              onSubmit: _submit,
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
          if (error != null) ...[
            const SizedBox(height: NytoSpace.sm),
            AuthErrorBanner(message: error),
          ] else ...[
            const SizedBox(height: NytoSpace.xs),
            Text(
              viaEmail
                  ? 'We’ll email you a 6-digit code.'
                  : '${_auth.phoneHint} · We’ll text you a 6-digit code.',
              style: NytoText.caption,
            ),
          ],
          const SizedBox(height: NytoSpace.lg),
          NytoReveal(
            index: 3,
            child: AuthPrimaryButton(
              label: 'Continue',
              loading: sending,
              enabled: _auth.canSubmitContact,
              onPressed: _submit,
              semanticsLabel:
                  viaEmail ? 'Continue with email' : 'Continue with phone',
            ),
          ),
          const SizedBox(height: NytoSpace.xs),
          Center(
            child: NytoButton.text(
              label: viaEmail ? 'Use phone instead' : 'Use email instead',
              icon: viaEmail
                  ? Icons.smartphone_rounded
                  : Icons.mail_outline_rounded,
              onPressed: canInteract ? _switchChannel : null,
            ),
          ),
          const SizedBox(height: NytoSpace.md),
          const AuthDivider(),
          const SizedBox(height: NytoSpace.lg),
          for (var i = 0; i < providers.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            NytoReveal(
              index: 4 + i,
              child: AuthSocialButton(
                variant: socialVariant(providers[i]),
                loading: exchanging == providers[i],
                enabled: canInteract,
                onPressed: canInteract ? () => _runProvider(providers[i]) : null,
              ),
            ),
          ],
          const SizedBox(height: NytoSpace.xl),
          const AuthLegalFooter(),
        ],
      ),
    );
  }

  void _runProvider(AuthProviderKind kind) {
    FocusScope.of(context).unfocus();
    switch (kind) {
      case AuthProviderKind.apple:
        _auth.signInWithApple();
      case AuthProviderKind.google:
        _auth.signInWithGoogle();
      case AuthProviderKind.facebook:
        _auth.signInWithFacebook();
      case AuthProviderKind.phone:
        break;
    }
  }
}

class _CountryButton extends StatelessWidget {
  const _CountryButton({
    required this.country,
    required this.onTap,
    required this.enabled,
  });

  final CountryDial country;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Country code ${country.name} ${country.dial}. Change',
      excludeSemantics: true,
      onTap: enabled ? onTap : null,
      child: NytoPressable(
        onTap: enabled ? onTap : null,
        child: Container(
          height: 58,
          padding: const EdgeInsets.symmetric(horizontal: NytoSpace.sm),
          decoration: BoxDecoration(
            color: NytoColors.surfaceElevated,
            borderRadius: BorderRadius.circular(NytoRadius.input),
            border: Border.all(color: NytoColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(country.flag, style: const TextStyle(fontSize: 20)),
              const SizedBox(width: 6),
              Text(
                country.dial,
                style: NytoText.bodyStrong.copyWith(fontSize: 16),
              ),
              const SizedBox(width: 2),
              const Icon(
                Icons.expand_more_rounded,
                size: 20,
                color: NytoColors.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PhoneField extends StatelessWidget {
  const _PhoneField({
    required this.controller,
    required this.focusNode,
    required this.maxLen,
    required this.enabled,
    required this.onChanged,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final int maxLen;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      keyboardType: TextInputType.phone,
      textInputAction: TextInputAction.done,
      autofillHints: const [AutofillHints.telephoneNumberNational],
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(maxLen),
      ],
      onChanged: onChanged,
      onSubmitted: (_) => onSubmit(),
      style: NytoText.headline.copyWith(
        fontSize: 18,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.4,
      ),
      cursorColor: NytoColors.cta,
      decoration: InputDecoration(
        hintText: 'Mobile number',
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 18,
        ),
      ),
    );
  }
}

class _EmailField extends StatelessWidget {
  const _EmailField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.onChanged,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.done,
      autocorrect: false,
      enableSuggestions: false,
      textCapitalization: TextCapitalization.none,
      autofillHints: const [AutofillHints.email],
      onChanged: onChanged,
      onSubmitted: (_) => onSubmit(),
      style: NytoText.headline.copyWith(
        fontSize: 17,
        fontWeight: FontWeight.w500,
      ),
      cursorColor: NytoColors.cta,
      decoration: const InputDecoration(
        hintText: 'you@example.com',
        prefixIcon: Icon(Icons.mail_outline_rounded, size: 20),
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      ),
    );
  }
}
