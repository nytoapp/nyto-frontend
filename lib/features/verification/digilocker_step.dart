import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/kyc/kyc_session.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

/// DigiLocker option for the ID step.
///
/// The DigiLocker partner sign-in is not wired to the backend yet, so this
/// screen says so plainly and steers the guest to an Aadhaar photo instead.
/// [OnboardingData.digilockerLinked] is set only when an ID was actually
/// submitted (debug builds can simulate it for local testing).
class DigilockerStep extends StatefulWidget {
  const DigilockerStep({
    super.key,
    required this.data,
    required this.onContinue,
    this.standalone = false,
  });

  final OnboardingData data;
  final VoidCallback onContinue;
  final bool standalone;

  @override
  State<DigilockerStep> createState() => _DigilockerStepState();
}

class _DigilockerStepState extends State<DigilockerStep> {
  bool _simulating = false;
  String? _error;

  /// Debug builds only: records an Aadhaar submission as if DigiLocker had
  /// returned it, so the rest of the flow can be exercised locally.
  Future<void> _debugSimulate() async {
    if (_simulating) return;
    setState(() {
      _simulating = true;
      _error = null;
    });
    try {
      await verificationApi.submitId(documentType: 'AADHAAR');
      // A new ID record needs a fresh selfie, so reset the selfie flag.
      await KycSession.clear();
      await KycSession.markDigilockerLinked();
      widget.data.digilockerLinked = true;
      if (mounted) widget.onContinue();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'We couldn’t reach NYTO. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _simulating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    Widget reveal(int i, Widget child) =>
        reduce ? child : NytoReveal(index: i, child: child);

    return OnboardingScaffold(
      step: 1,
      totalSteps: 2,
      showProgress: false,
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          NytoButton(
            label: 'Use an Aadhaar photo instead',
            icon: Icons.photo_camera_outlined,
            onPressed: widget.onContinue,
          ),
          if (kDebugMode) ...[
            const SizedBox(height: NytoSpace.xxs),
            NytoButton.text(
              label: 'Simulate DigiLocker (debug build)',
              loading: _simulating,
              onPressed: _debugSimulate,
            ),
          ],
        ],
      ),
      child: ListView(
        padding: const EdgeInsets.only(bottom: NytoSpace.xl),
        children: [
          reveal(
            0,
            NytoScreenTitle(
              eyebrow: widget.standalone ? 'Step 1 of 2' : null,
              title: 'DigiLocker',
              subtitle:
                  'Share your Aadhaar straight from the government’s DigiLocker, instead of taking a photo of it.',
            ),
          ),
          const SizedBox(height: NytoSpace.xl),
          reveal(
            1,
            NytoCard(
              padding: const EdgeInsets.all(NytoSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const NytoIconTile(
                        icon: Icons.cloud_done_outlined,
                        size: 44,
                        accent: true,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          'Not switched on yet',
                          style: NytoText.title3,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: NytoSpace.md),
                  Text(
                    'We’re still connecting NYTO to DigiLocker, so it can’t be used to verify right now. An Aadhaar photo works just as well and takes a minute.',
                    style: NytoText.callout,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: NytoSpace.section),
          reveal(2, const NytoSectionHeader(title: 'When it’s live')),
          const SizedBox(height: NytoSpace.md),
          reveal(
            3,
            const Column(
              children: [
                _Point(
                  icon: Icons.login_rounded,
                  text:
                      'You sign in to DigiLocker in your browser — no app needed.',
                ),
                _Point(
                  icon: Icons.task_alt_rounded,
                  text: 'You approve sharing your Aadhaar with NYTO, once.',
                ),
                _Point(
                  icon: Icons.lock_outline_rounded,
                  text:
                      'We keep your verified status, not your Aadhaar number.',
                ),
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: NytoSpace.sm),
            NytoErrorBanner(
              message: _error!,
              onDismiss: () => setState(() => _error = null),
            ),
          ],
        ],
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: NytoSpace.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: NytoColors.cta),
          const SizedBox(width: NytoSpace.sm),
          Expanded(child: Text(text, style: NytoText.callout)),
        ],
      ),
    );
  }
}
