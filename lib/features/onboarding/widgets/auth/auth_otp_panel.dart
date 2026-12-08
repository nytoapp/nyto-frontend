import 'package:flutter/material.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_controller.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_flow_state.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_header.dart';
import 'package:nyto_app/features/onboarding/widgets/otp_pin_field.dart';

/// Code entry after a phone number or email has been submitted.
class AuthOtpPanel extends StatefulWidget {
  const AuthOtpPanel({super.key, required this.auth});

  final AuthController auth;

  @override
  State<AuthOtpPanel> createState() => _AuthOtpPanelState();
}

class _AuthOtpPanelState extends State<AuthOtpPanel> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.auth.code);
  }

  @override
  void didUpdateWidget(covariant AuthOtpPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncCode();
  }

  void _syncCode() {
    final code = widget.auth.code;
    if (code != _controller.text) {
      _controller.value = TextEditingValue(
        text: code,
        selection: TextSelection.collapsed(offset: code.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = widget.auth;
    final state = auth.state;
    final viaEmail = auth.channel == AuthChannel.email;
    final destination = _spaceCountryCode(
      state.maskedDestination ?? auth.destinationLabel,
    );
    final verifying = state.busy == AuthBusy.verifyingCode;
    final hasError = state.error != null;
    final attemptsLeft = auth.attemptsLeft;

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: NytoSpace.md),
      physics: const ClampingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AuthEditorialHeader(
            eyebrow: viaEmail ? 'Check your inbox' : 'Check your messages',
            title: 'Enter the code',
            subtitle: 'We sent a 6-digit code to $destination.',
          ),
          AuthBackLink(
            label: viaEmail ? 'Change email' : 'Change number',
            icon: Icons.edit_outlined,
            onTap: state.canInteract ? auth.goBack : null,
          ),
          const SizedBox(height: NytoSpace.md),
          NytoReveal(
            index: 2,
            child: OtpPinField(
              controller: _controller,
              onChanged: auth.setCode,
              hasError: hasError && auth.code.isEmpty,
              enabled: !verifying,
            ),
          ),
          const SizedBox(height: NytoSpace.md),
          if (hasError) ...[
            NytoErrorBanner(
              message: state.error!,
              title: auth.failedAttempts > 0 && attemptsLeft > 0
                  ? '$attemptsLeft ${attemptsLeft == 1 ? 'attempt' : 'attempts'} left'
                  : null,
            ),
            const SizedBox(height: NytoSpace.md),
          ],
          if (verifying)
            _StatusLine(
              loading: true,
              text: 'Checking your code…',
            )
          else if (state.autofillActive && auth.code.isEmpty && !hasError)
            const _StatusLine(
              icon: Icons.sms_outlined,
              text: 'We’ll fill the code in when the message arrives.',
            ),
          const SizedBox(height: NytoSpace.xs),
          _ResendRow(
            canResend: state.canResend,
            countdown: state.resendCountdown,
            isResending: state.busy == AuthBusy.resendingCode,
            onResend: auth.resendCode,
          ),
        ],
      ),
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.text, this.icon, this.loading = false});

  final String text;
  final IconData? icon;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Row(
        children: [
          if (loading)
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 1.8,
                color: NytoColors.cta,
              ),
            )
          else if (icon != null)
            Icon(icon, size: 16, color: NytoColors.muted),
          const SizedBox(width: NytoSpace.xs),
          Expanded(child: Text(text, style: NytoText.footnote)),
        ],
      ),
    );
  }
}

class _ResendRow extends StatelessWidget {
  const _ResendRow({
    required this.canResend,
    required this.countdown,
    required this.isResending,
    required this.onResend,
  });

  final bool canResend;
  final Duration countdown;
  final bool isResending;
  final VoidCallback onResend;

  String get _clock {
    final s = countdown.inSeconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    if (isResending) {
      return const _StatusLine(loading: true, text: 'Sending a new code…');
    }

    if (!canResend && countdown > Duration.zero) {
      return Semantics(
        label: 'You can resend the code in ${countdown.inSeconds} seconds',
        excludeSemantics: true,
        child: SizedBox(
          height: 46,
          child: Row(
            children: [
              Text('Didn’t get it? Resend in ', style: NytoText.footnote),
              Text(
                _clock,
                style: NytoText.mono.copyWith(color: NytoColors.headline),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      children: [
        Text('Didn’t get it?', style: NytoText.footnote),
        const SizedBox(width: NytoSpace.xxs),
        NytoButton.text(
          label: 'Resend code',
          onPressed: canResend ? onResend : null,
        ),
      ],
    );
  }
}

/// "+9163•••••513" -> "+91 63•••••513" so the number reads naturally.
String _spaceCountryCode(String d) {
  final m = RegExp(r'^\+(91|1|44|971|65|61)(?=[0-9•])').firstMatch(d);
  if (m == null || d.contains(' ')) return d;
  return '+${m.group(1)} ${d.substring(m.end)}';
}
