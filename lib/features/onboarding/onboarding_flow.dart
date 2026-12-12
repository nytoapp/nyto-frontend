import 'package:flutter/material.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/auth/auth_user.dart';
import 'package:nyto_app/core/profile/profile_name.dart';
import 'package:nyto_app/features/home/home_screen.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/steps/age_step.dart';
import 'package:nyto_app/features/onboarding/steps/auth_step.dart';
import 'package:nyto_app/features/onboarding/steps/energy_step.dart';
import 'package:nyto_app/features/onboarding/steps/first_name_step.dart';
import 'package:nyto_app/features/onboarding/steps/gender_step.dart';
import 'package:nyto_app/features/onboarding/steps/intents_step.dart';
import 'package:nyto_app/features/onboarding/steps/interests_step.dart';
import 'package:nyto_app/features/onboarding/steps/notifications_step.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

/// Signed-in but profile onboarding still incomplete.
bool onboardingNeedsCompletion(AuthUser user) {
  final name = user.firstName?.trim() ?? '';
  if (name.isEmpty || name == 'Guest') return true;
  final dob = user.dateOfBirth?.trim() ?? '';
  if (dob.isEmpty) return true;
  return false;
}

OnboardingData onboardingDataFromUser(AuthUser user) {
  final data = OnboardingData();
  final name = user.firstName?.trim() ?? '';
  if (name.isNotEmpty && name != 'Guest') data.firstName = name;
  final gender = user.gender?.trim();
  if (gender != null && gender.isNotEmpty) data.gender = gender;
  final dob = user.dateOfBirth?.trim();
  if (dob != null && dob.isNotEmpty) data.dateOfBirth = dob;
  final phone = user.phone?.trim();
  if (phone != null && phone.isNotEmpty) data.phone = phone;
  final email = user.email?.trim();
  if (email != null && email.isNotEmpty) data.email = email;
  return data;
}

/// PHASE 1 — before sign-in. Steps 2–5 of 10 (step 1 is the welcome video).
///
/// What brings you → what you're into → phone → code.
///
/// On OTP/social success the entire stack (Welcome included) is wiped via
/// [Navigator.pushAndRemoveUntil] and replaced by [PostAuthOnboardingFlow].
/// Phone / OTP / Welcome can never reappear through Back.
class OnboardingFlow extends StatefulWidget {
  const OnboardingFlow({super.key});

  @override
  State<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends State<OnboardingFlow> {
  final OnboardingData _data = OnboardingData();
  bool _openingAuth = false;

  void _open(Widget page) {
    Navigator.of(context).push(onboardingRoute(page));
  }

  void _toInterests() => _open(InterestsStep(data: _data, onContinue: _toAuth));

  void _toAuth() {
    if (_openingAuth) return;
    _openingAuth = true;
    Navigator.of(context).push(onboardingRoute(AuthStep(data: _data, onContinue: _enterPostAuth))).whenComplete(() {
      if (mounted) _openingAuth = false;
    });
  }

  /// Hard auth boundary — no auth routes remain in history.
  void _enterPostAuth() {
    Navigator.of(context).pushAndRemoveUntil(onboardingRoute(PostAuthOnboardingFlow(data: _data)), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    return IntentsStep(data: _data, onContinue: _toInterests);
  }
}

/// PHASE 2 — after sign-in. Steps 6–10 of 10.
///
/// Gender → first name → birthday → social energy → notifications → Home.
/// Answers from phase 1 (intents, interests) are saved the moment the
/// account exists, so a cold start can never lose them.
///
/// [GenderStep] is the stack root. Android / in-app Back never crosses into
/// authentication. Name may pop back to Gender; Gender cannot pop further.
class PostAuthOnboardingFlow extends StatefulWidget {
  const PostAuthOnboardingFlow({super.key, required this.data});

  final OnboardingData data;

  @override
  State<PostAuthOnboardingFlow> createState() => _PostAuthOnboardingFlowState();
}

class _PostAuthOnboardingFlowState extends State<PostAuthOnboardingFlow> {
  OnboardingData get _data => widget.data;
  bool _openingName = false;
  bool _openingAge = false;

  @override
  void initState() {
    super.initState();
    // Resume at the first missing required field (gender → name → DOB).
    _savePreAuthAnswers();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _resumeFromProfile();
    });
  }

  /// Phase-1 answers were collected before there was an account to save
  /// them to; persist them now.
  void _savePreAuthAnswers() {
    final body = <String, dynamic>{
      if (_data.intents.isNotEmpty) 'intents': _data.intents.toList(),
      if (_data.interests.isNotEmpty) 'interests': _data.interests.toList(),
    };
    _patchMe(body);
  }

  void _resumeFromProfile() {
    final g = _data.gender?.trim() ?? '';
    if (g.isEmpty) return;

    final name = _data.firstName.trim();
    final needsName = name.isEmpty || name == 'Guest';
    final needsDob = (_data.dateOfBirth ?? '').trim().isEmpty;

    if (needsName) {
      _openFirstName();
      return;
    }
    if (needsDob) {
      _openAge();
      return;
    }

    // Required profile already on server — don't trap returning users here.
    _goHome();
  }

  void _open(Widget page) {
    Navigator.of(context).push(onboardingRoute(page));
  }

  Future<void> _saveFirstName() async {
    final name = _data.firstName.trim();
    if (name.length < 2) return;
    try {
      _data.firstName = await ProfileName.save(name);
    } catch (_) {}
  }

  /// Persist a slice of profile immediately so cold start can't rewind.
  Future<void> _patchMe(Map<String, dynamic> body) async {
    if (body.isEmpty) return;
    try {
      await authApi.updateMe(body);
    } catch (_) {}
  }

  Future<void> _syncProfile() async {
    await _saveFirstName();
    final body = _data.toProfilePatch();
    body.remove('firstName');
    if (body.isEmpty) return;
    await _patchMe(body);
  }

  void _goHome() {
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(onboardingRoute(const HomeScreen()), (_) => false);
  }

  Future<void> _finish() async {
    await _syncProfile();
    if (!mounted) return;
    _goHome();
  }

  Future<void> _afterGenderSelected() async {
    final g = _data.gender?.trim() ?? '';
    if (g.isNotEmpty) {
      await _patchMe({'gender': g});
    }
    if (!mounted) return;
    _openFirstName();
  }

  void _openFirstName() {
    if (_openingName) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _openingName = true;
    Navigator.of(context)
        .push(
          onboardingRoute(
            FirstNameStep(
              data: _data,
              allowBack: true,
              // FirstNameStep already saved the name before calling back.
              onContinue: _openAge,
            ),
          ),
        )
        .whenComplete(() {
          if (mounted) _openingName = false;
        });
  }

  void _openAge() {
    if (_openingAge) return;
    _openingAge = true;
    Navigator.of(context)
        .push(
          onboardingRoute(
            AgeStep(
              data: _data,
              onContinue: () {
                final dob = _data.dateOfBirth?.trim() ?? '';
                if (dob.isNotEmpty) {
                  _patchMe({'dateOfBirth': dob});
                }
                _toEnergy();
              },
            ),
          ),
        )
        .whenComplete(() {
          if (mounted) _openingAge = false;
        });
  }

  void _toEnergy() => _open(EnergyStep(data: _data, onContinue: _toNotifications));

  void _toNotifications() {
    _syncProfile();
    _open(NotificationsStep(data: _data, onFinish: _finish));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: GenderStep(
        data: _data,
        allowBack: false,
        onSelected: () {
          _afterGenderSelected();
        },
      ),
    );
  }
}
