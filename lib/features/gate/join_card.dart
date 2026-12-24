import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/auth/auth_user.dart';
import 'package:nyto_app/core/auth/guest_session.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/explore/explore_format.dart';
import 'package:nyto_app/features/onboarding/day_card_onboarding.dart';
import 'package:nyto_app/features/onboarding/onboarding_flow.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_controller.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_flow_state.dart';
import 'package:nyto_app/features/onboarding/widgets/country_code_sheet.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';
import 'package:nyto_app/features/onboarding/widgets/otp_pin_field.dart';

/// What the front of the join card shows: the thing the guest reached for.
class JoinFace {
  const JoinFace({required this.icon, required this.eyebrow, required this.title, required this.line, this.photo, this.category});

  /// The plan itself, so signing in feels like holding its ticket.
  factory JoinFace.plan(PlanCard p) => JoinFace(
    icon: LucideIcons.ticket,
    eyebrow: 'Save your spot',
    title: p.title,
    line: '${ExploreFormat.when(p.startsAt)} · ${p.whereLine()}',
    photo: p.photo,
    category: p.category,
  );

  static const host = JoinFace(
    icon: LucideIcons.sparkles,
    eyebrow: 'Host a plan',
    title: 'Bring people together',
    line: 'Pick a place and a time. NYTO fills the seats.',
  );
  static const spare = JoinFace(
    icon: LucideIcons.ticket,
    eyebrow: 'Post a spare',
    title: 'Pass on a ticket or a spot',
    line: 'Free to post. Someone nearby takes it.',
  );
  static const chats = JoinFace(
    icon: LucideIcons.messageCircle,
    eyebrow: 'Chats',
    title: 'Talk to your plan’s group',
    line: 'Every plan you join opens a group chat with the people going.',
  );
  static const passes = JoinFace(
    icon: LucideIcons.ticket,
    eyebrow: 'Passes',
    title: 'Your entry passes live here',
    line: 'Show the code at the door and walk in.',
  );
  static const profile = JoinFace(
    icon: LucideIcons.user,
    eyebrow: 'Your profile',
    title: 'Make NYTO yours',
    line: 'Your plans, your clubs and the people you meet.',
  );
  static const activity = JoinFace(
    icon: LucideIcons.bell,
    eyebrow: 'Activity',
    title: 'Never miss a reply',
    line: 'Invites, requests and updates from your plans.',
  );
  static const signIn = JoinFace(
    icon: LucideIcons.sparkles,
    eyebrow: 'Welcome back',
    title: 'Pick up where you left off',
    line: 'Your plans, passes and chats are waiting.',
  );

  final IconData icon;
  final String eyebrow;
  final String title;
  final String line;
  final String? photo;
  final DsCategory? category;
}

/// Makes sure the person is a member before an action that needs an account.
///
/// Members pass straight through. Guests get the join sheet: it rises over the
/// screen they are on, shows what they reached for, and asks for their number.
/// Returns true when they are signed in and the action can go on.
Future<bool> requireMember(BuildContext context, {required JoinFace face}) async {
  if (GuestSession.isSignedIn) return true;
  final user = await Navigator.of(context).push<AuthUser>(_JoinSheetRoute(face));
  if (user == null || !context.mounted) return false;
  GuestSession.markSignedIn();
  if (onboardingNeedsCompletion(user)) {
    // New account: one card of profile, then straight on with what they tapped.
    final done = await Navigator.of(context).push<bool>(onboardingRoute(DayCardOnboarding(user: user, returnWhenDone: true)));
    return done == true;
  }
  return true;
}

class _JoinSheetRoute extends PopupRoute<AuthUser> {
  _JoinSheetRoute(this.face);

  final JoinFace face;

  @override
  Color? get barrierColor => const Color(0x6618181B);
  @override
  bool get barrierDismissible => true;
  @override
  String? get barrierLabel => 'Close';
  @override
  Duration get transitionDuration => const Duration(milliseconds: 420);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 240);

  @override
  Widget buildPage(BuildContext context, Animation<double> a, Animation<double> s) => _JoinSheet(face: face);

  @override
  Widget buildTransitions(BuildContext context, Animation<double> a, Animation<double> s, Widget child) {
    final rise = CurvedAnimation(parent: a, curve: Curves.easeOutQuint, reverseCurve: Curves.easeInCubic);
    return AnimatedBuilder(
      animation: rise,
      builder: (_, child) => BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 6 * rise.value, sigmaY: 6 * rise.value),
        child: FractionalTranslation(translation: Offset(0, 1 - rise.value), child: child),
      ),
      child: child,
    );
  }
}

class _JoinSheet extends StatefulWidget {
  const _JoinSheet({required this.face});

  final JoinFace face;

  @override
  State<_JoinSheet> createState() => _JoinSheetState();
}

/// One sheet, three moments: your number → the code → you're in.
class _JoinSheetState extends State<_JoinSheet> {
  final AuthController _auth = AuthController();
  AuthUser? _done;

  @override
  void initState() {
    super.initState();
    _auth.addListener(_onAuth);
  }

  @override
  void dispose() {
    _auth
      ..removeListener(_onAuth)
      ..dispose();
    super.dispose();
  }

  void _onAuth() {
    if (!mounted) return;
    setState(() {});
    final user = _auth.user;
    if (user == null || _done != null) return;
    final stage = _auth.state.stage;
    if (stage != AuthStage.otpVerify && stage != AuthStage.confirm) return;
    _done = user;
    unawaited(_celebrate(user));
  }

  Future<void> _celebrate(AuthUser user) async {
    FocusScope.of(context).unfocus();
    HapticFeedback.mediumImpact();
    await Future<void>.delayed(const Duration(milliseconds: 1250));
    if (mounted) Navigator.of(context).pop(user);
  }

  void _back() {
    if (_done != null) return;
    if (_auth.state.stage == AuthStage.otpVerify) {
      _auth.goBack();
      return;
    }
    Navigator.of(context).pop();
  }

  Future<void> _pickCountry() async {
    final picked = await showCountryCodeSheet(context, selected: _auth.country);
    if (picked != null && mounted) _auth.setCountry(picked);
  }

  @override
  Widget build(BuildContext context) {
    final onCode = _auth.state.stage == AuthStage.otpVerify;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final Widget step;
    if (_done != null) {
      step = _Welcome(key: const ValueKey('in'), user: _done);
    } else if (onCode) {
      step = _CodeStep(key: const ValueKey('code'), auth: _auth);
    } else {
      step = _NumberStep(key: const ValueKey('number'), auth: _auth, onPickCountry: _pickCountry);
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Align(
        alignment: Alignment.bottomCenter,
        child: AnimatedPadding(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.only(bottom: keyboard),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Material(
              color: DsColors.card,
              clipBehavior: Clip.antiAlias,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
              child: Padding(
                padding: EdgeInsets.fromLTRB(22, 10, 22, 18 + (keyboard > 0 ? 0 : safeBottom)),
                child: AnimatedSize(
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(color: DsColors.border, borderRadius: BorderRadius.circular(2)),
                        ),
                      ),
                      const SizedBox(height: 18),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: _done == null ? _Reason(face: widget.face) : const SizedBox(width: double.infinity),
                      ),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 280),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, a) => FadeTransition(
                          opacity: a,
                          child: SlideTransition(
                            position: Tween(begin: const Offset(0.06, 0), end: Offset.zero).animate(a),
                            child: child,
                          ),
                        ),
                        layoutBuilder: (current, previous) =>
                            Stack(alignment: Alignment.topCenter, children: [...previous, if (current != null) current]),
                        child: step,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Why the sheet is up: the plan itself, or the part of the app they opened.
class _Reason extends StatelessWidget {
  const _Reason({required this.face});

  final JoinFace face;

  @override
  Widget build(BuildContext context) {
    final photo = face.photo != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              width: 60,
              height: 60,
              child: photo
                  ? DsPhoto(face.photo, category: face.category)
                  : DecoratedBox(
                      decoration: const BoxDecoration(gradient: DsGradients.brand),
                      child: Icon(face.icon, color: Colors.white, size: 26),
                    ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(face.eyebrow.toUpperCase(), style: DsText.eyebrow.c(DsColors.terracotta).copyWith(fontSize: 11)),
                const SizedBox(height: 4),
                Text(face.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: DsText.title4),
                const SizedBox(height: 3),
                Text(face.line, maxLines: 2, overflow: TextOverflow.ellipsis, style: DsText.caption),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Step one: a single field that is the account.
class _NumberStep extends StatefulWidget {
  const _NumberStep({super.key, required this.auth, required this.onPickCountry});

  final AuthController auth;
  final VoidCallback onPickCountry;

  @override
  State<_NumberStep> createState() => _NumberStepState();
}

class _NumberStepState extends State<_NumberStep> {
  late final TextEditingController _text = TextEditingController(text: widget.auth.phoneRaw);
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(covariant _NumberStep old) {
    super.didUpdateWidget(old);
    final v = widget.auth.phoneRaw;
    if (v == _text.text) return;
    _text.value = TextEditingValue(
      text: v,
      selection: TextSelection.collapsed(offset: v.length),
    );
  }

  @override
  void dispose() {
    _focus
      ..removeListener(_onFocus)
      ..dispose();
    _text.dispose();
    super.dispose();
  }

  void _onFocus() {
    setState(() {});
    if (_focus.hasFocus) widget.auth.requestPhoneNumberHint();
  }

  void _submit() {
    if (widget.auth.canSubmitContact) widget.auth.sendCode();
  }

  @override
  Widget build(BuildContext context) {
    final auth = widget.auth;
    final state = auth.state;
    final error = state.error ?? auth.phoneInput.error;
    final live = _focus.hasFocus;
    final borderColor = error != null
        ? DsColors.danger
        : live
        ? DsColors.ink
        : DsColors.border;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Your mobile number', style: DsText.labelSm.c(DsColors.ink2)),
        const SizedBox(height: 8),
        AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 58,
          decoration: BoxDecoration(
            color: live ? DsColors.card : DsColors.canvas,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor, width: live || error != null ? 1.6 : 1),
          ),
          child: Row(
            children: [
              InkWell(
                onTap: state.canInteract ? widget.onPickCountry : null,
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    children: [
                      Text(auth.country.flag, style: const TextStyle(fontSize: 18)),
                      const SizedBox(width: 6),
                      Text(auth.country.dial, style: DsText.bodyStrong),
                      Icon(Icons.expand_more_rounded, size: 18, color: DsColors.faint),
                    ],
                  ),
                ),
              ),
              Container(width: 1, height: 26, color: DsColors.border),
              Expanded(
                child: TextField(
                  controller: _text,
                  focusNode: _focus,
                  enabled: state.canInteract,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.telephoneNumberNational],
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(auth.country.maxLen)],
                  onChanged: auth.setPhone,
                  onSubmitted: (_) => _submit(),
                  style: DsText.headline.copyWith(fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: 0.6),
                  cursorColor: DsColors.terracotta,
                  decoration: InputDecoration(
                    hintText: '98765 43210',
                    hintStyle: DsText.headline.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.w500,
                      color: DsColors.faint,
                      letterSpacing: 0.6,
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          layoutBuilder: (current, previous) =>
              Stack(alignment: Alignment.centerLeft, children: [...previous, if (current != null) current]),
          child: Text(
            error ?? 'We’ll text you a 6-digit code. No passwords.',
            key: ValueKey(error),
            style: DsText.caption.c(error != null ? DsColors.danger : DsColors.muted),
          ),
        ),
        const SizedBox(height: 18),
        DsButton(
          'Send code',
          style: DsButtonStyle.brand,
          expand: true,
          trailingIcon: LucideIcons.arrowRight,
          loading: state.busy == AuthBusy.sendingCode,
          onTap: auth.canSubmitContact ? _submit : null,
        ),
        const SizedBox(height: 12),
        Text(
          'By continuing you accept NYTO’s Terms and Privacy Policy.',
          textAlign: TextAlign.center,
          style: DsText.caption.copyWith(fontSize: 12, color: DsColors.faint),
        ),
      ],
    );
  }
}

/// Step two: the code. It checks itself once all six digits are in.
class _CodeStep extends StatefulWidget {
  const _CodeStep({super.key, required this.auth});

  final AuthController auth;

  @override
  State<_CodeStep> createState() => _CodeStepState();
}

class _CodeStepState extends State<_CodeStep> {
  late final TextEditingController _text = TextEditingController(text: widget.auth.code);

  @override
  void didUpdateWidget(covariant _CodeStep old) {
    super.didUpdateWidget(old);
    final v = widget.auth.code;
    if (v == _text.text) return;
    _text.value = TextEditingValue(
      text: v,
      selection: TextSelection.collapsed(offset: v.length),
    );
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = widget.auth;
    final state = auth.state;
    final verifying = state.busy == AuthBusy.verifyingCode;
    final sentTo = _spaceDial(state.maskedDestination ?? auth.destinationLabel);
    final s = state.resendCountdown.inSeconds;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: 'Code sent to ',
                  style: DsText.caption,
                  children: [TextSpan(text: sentTo, style: DsText.labelSm.c(DsColors.ink))],
                ),
              ),
            ),
            DsTextButton(label: 'Change', onPressed: state.canInteract ? auth.goBack : null),
          ],
        ),
        const SizedBox(height: 10),
        OtpPinField(controller: _text, onChanged: auth.setCode, hasError: state.error != null && auth.code.isEmpty, enabled: !verifying),
        const SizedBox(height: 12),
        SizedBox(
          height: 40,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: verifying
                ? Row(
                    key: const ValueKey('v'),
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: DsColors.terracotta)),
                      const SizedBox(width: 8),
                      Text('Checking…', style: DsText.caption),
                    ],
                  )
                : state.error != null
                ? Center(
                    key: const ValueKey('e'),
                    child: Text(state.error!, textAlign: TextAlign.center, style: DsText.caption.c(DsColors.danger)),
                  )
                : state.busy == AuthBusy.resendingCode
                ? Center(
                    key: const ValueKey('r'),
                    child: Text('Sending a new code…', style: DsText.caption),
                  )
                : state.canResend
                ? Center(
                    key: const ValueKey('c'),
                    child: DsTextButton(label: 'Send a new code', onPressed: auth.resendCode),
                  )
                : Center(
                    key: const ValueKey('t'),
                    child: Text(
                      'New code in ${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}',
                      style: DsText.caption.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

/// The moment it works: a check that lands, and your name.
class _Welcome extends StatefulWidget {
  const _Welcome({super.key, required this.user});

  final AuthUser? user;

  @override
  State<_Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends State<_Welcome> with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..forward();

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.user?.firstName?.trim();
    final ring = CurvedAnimation(
      parent: _pop,
      curve: const Interval(0, 0.6, curve: Curves.easeOutCubic),
    );
    final tick = CurvedAnimation(
      parent: _pop,
      curve: const Interval(0.25, 1, curve: Curves.elasticOut),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 88,
            height: 88,
            child: Stack(
              alignment: Alignment.center,
              children: [
                FadeTransition(
                  opacity: ReverseAnimation(ring),
                  child: ScaleTransition(
                    scale: Tween(begin: 0.6, end: 1.5).animate(ring),
                    child: Container(
                      decoration: BoxDecoration(shape: BoxShape.circle, color: DsColors.terracotta.withValues(alpha: 0.25)),
                    ),
                  ),
                ),
                ScaleTransition(
                  scale: tick,
                  child: Container(
                    width: 68,
                    height: 68,
                    decoration: const BoxDecoration(shape: BoxShape.circle, gradient: DsGradients.brand),
                    child: const Icon(LucideIcons.check, color: Colors.white, size: 32),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(name == null || name.isEmpty ? 'You’re in' : 'You’re in, $name', style: DsText.title2),
          const SizedBox(height: 4),
          Text('Picking up where you left off', style: DsText.caption),
        ],
      ),
    );
  }
}

/// "+9190•••••851" reads as "+91 90•••••851".
String _spaceDial(String d) {
  final m = RegExp(r"^\+(91|1|44|971|65|61)(?=[0-9•])").firstMatch(d);
  if (m == null || d.contains(" ")) return d;
  return "+${m.group(1)} ${d.substring(m.end)}";
}
