import 'package:flutter/material.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_header.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/facebook_logo_mark.dart';
import 'package:nyto_app/features/onboarding/widgets/google_g_logo.dart';

/// Shown after a social provider signed the user in, so they can confirm which
/// account NYTO will use before continuing.
class AuthConfirmPanel extends StatelessWidget {
  const AuthConfirmPanel({super.key, required this.provider, required this.label, required this.onBack, required this.onSwitch});

  final String provider;
  final String label;
  final VoidCallback onBack;
  final VoidCallback onSwitch;

  Widget _providerMark() => switch (provider) {
    'Apple' => const AppleLogoMark(size: 14, color: Colors.white),
    'Facebook' => const FacebookLogoMark(size: 16),
    _ => const GoogleGLogo(size: 14),
  };

  @override
  Widget build(BuildContext context) {
    final initial = label.trim().isNotEmpty ? label.trim()[0].toUpperCase() : '?';

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: NytoSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AuthEditorialHeader(eyebrow: 'Signed in', title: 'Is this you?', subtitle: 'We’ll use this account for your NYTO seat.'),
          const SizedBox(height: NytoSpace.xl),
          NytoReveal(
            index: 2,
            child: Semantics(
              label: '$provider account, $label',
              excludeSemantics: true,
              child: DsCard(
                padding: const EdgeInsets.all(NytoSpace.md),
                child: Row(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(shape: BoxShape.circle, color: DsColors.cream),
                          child: Text(initial, style: DsText.title2.copyWith(color: DsColors.ink)),
                        ),
                        Positioned(
                          right: -2,
                          bottom: -2,
                          child: Container(
                            width: 24,
                            height: 24,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: provider == 'Apple' ? Colors.black : DsColors.card,
                              border: Border.all(color: DsColors.card, width: 2),
                            ),
                            child: _providerMark(),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: NytoSpace.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label.isEmpty ? '$provider account' : label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DsText.bodyStrong,
                          ),
                          const SizedBox(height: 2),
                          Text('via $provider', style: DsText.caption),
                        ],
                      ),
                    ),
                    const Icon(Icons.check_circle_rounded, color: DsColors.ink, size: 22),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: NytoSpace.md),
          Row(
            children: [
              DsTextButton(label: provider == 'Google' ? 'Use another Google account' : 'Use another account', onPressed: onSwitch),
            ],
          ),
          Row(
            children: [DsTextButton(label: 'Other ways to sign in', onPressed: onBack)],
          ),
        ],
      ),
    );
  }
}
