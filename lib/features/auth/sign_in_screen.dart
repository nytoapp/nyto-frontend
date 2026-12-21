import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:nyto_app/core/auth/auth_user.dart';
import 'package:nyto_app/features/home/home_screen.dart';
import 'package:nyto_app/features/onboarding/day_card_onboarding.dart';
import 'package:nyto_app/features/onboarding/onboarding_flow.dart';
import 'package:nyto_app/features/onboarding/steps/auth_step.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_choice_panel.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_controller.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_flow_state.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_otp_panel.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_primary_button.dart';
import 'package:nyto_app/features/onboarding/widgets/country_code_sheet.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

/// Returning-guest entry. Same hub as sign-up — phone or email code, or a
/// social account — so whichever way someone joined, they can get back in.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, this.controller});

  /// Injected in tests; otherwise the screen owns its own controller.
  final AuthController? controller;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  late final AuthController _auth;
  late final bool _ownsController;
  bool _entered = false;

  bool get _isIos => defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _auth = (widget.controller ?? AuthController())..addListener(_onAuthChanged);
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    if (_ownsController) _auth.dispose();
    super.dispose();
  }

  void _onAuthChanged() {
    if (!mounted) return;
    setState(() {});
    final user = _auth.user;
    if (user == null || _entered) return;
    // A returning guest picked the account themselves — no confirm step.
    if (_auth.state.stage == AuthStage.otpVerify || _auth.state.stage == AuthStage.confirm) {
      _entered = true;
      _enterApp(user);
    }
  }

  /// Same gate as splash — incomplete profiles resume post-auth onboarding.
  void _enterApp(AuthUser user) {
    if (!mounted) return;
    if (onboardingNeedsCompletion(user)) {
      Navigator.of(context).pushAndRemoveUntil(onboardingRoute(DayCardOnboarding(user: user)), (_) => false);
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(onboardingRoute(const HomeScreen()), (_) => false);
  }

  Future<void> _pickCountry() async {
    final picked = await showCountryCodeSheet(context, selected: _auth.country);
    if (picked != null && mounted) _auth.setCountry(picked);
  }

  void _onBack() {
    if (!_auth.goBack()) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final state = _auth.state;
    final onCode = state.stage == AuthStage.otpVerify;
    final verifying = state.busy == AuthBusy.verifyingCode;

    return PopScope(
      canPop: state.stage == AuthStage.choice && !state.isLocked,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _auth.goBack();
      },
      child: OnboardingScaffold(
        step: 0,
        totalSteps: 1,
        showProgress: false,
        resizeForKeyboard: true,
        onBack: _onBack,
        footer: onCode
            ? AuthFooterButton(
                label: 'Sign in',
                loading: verifying || (_entered && _auth.user != null),
                enabled: _auth.canSubmitCode,
                onPressed: _auth.canSubmitCode ? _auth.verifyCode : null,
              )
            : null,
        child: AuthStageSwitcher(
          stage: onCode ? AuthStage.otpVerify : AuthStage.choice,
          child: onCode
              ? AuthOtpPanel(auth: _auth)
              : AuthChoicePanel(
                  auth: _auth,
                  isIos: _isIos,
                  onPickCountry: _pickCountry,
                  eyebrow: 'Welcome back',
                  title: 'Good to see you again',
                  subtitle: 'Enter the number you joined with. We’ll text you a code.',
                  // Phone sign-in only for now; Google and Apple come with the store listings.
                  phoneOnly: true,
                ),
        ),
      ),
    );
  }
}
