import 'dart:async';
import 'package:nyto_app/features/explore/plan_detail_screen.dart' show GlassCircle;
import 'dart:math' as math;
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
import 'package:nyto_app/features/onboarding/widgets/auth/auth_choice_panel.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_controller.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_flow_state.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_otp_panel.dart';
import 'package:nyto_app/features/onboarding/widgets/country_code_sheet.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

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
/// Members pass straight through. Guests get the join card: the thing they
/// tapped flips over and asks for their number, right on top of the screen
/// they are on. Returns true when they are signed in and the action can go on.
Future<bool> requireMember(BuildContext context, {required JoinFace face}) async {
  if (GuestSession.isSignedIn) return true;
  final user = await Navigator.of(context).push<AuthUser>(_JoinCardRoute(face));
  if (user == null || !context.mounted) return false;
  GuestSession.markSignedIn();
  if (onboardingNeedsCompletion(user)) {
    // New account: one card of profile, then straight on with what they tapped.
    final done = await Navigator.of(context).push<bool>(onboardingRoute(DayCardOnboarding(user: user, returnWhenDone: true)));
    return done == true;
  }
  return true;
}

class _JoinCardRoute extends PageRoute<AuthUser> {
  _JoinCardRoute(this.face);

  final JoinFace face;

  @override
  bool get opaque => false;
  @override
  bool get barrierDismissible => false;
  @override
  Color? get barrierColor => null;
  @override
  String? get barrierLabel => null;
  @override
  bool get maintainState => true;
  @override
  Duration get transitionDuration => const Duration(milliseconds: 320);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 260);

  @override
  Widget buildPage(BuildContext context, Animation<double> a, Animation<double> s) => _JoinCardPage(face: face);

  @override
  Widget buildTransitions(BuildContext context, Animation<double> a, Animation<double> s, Widget child) {
    final curved = CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    return AnimatedBuilder(
      animation: curved,
      builder: (_, __) => Stack(
        fit: StackFit.expand,
        children: [
          // Blur and dim what is behind, so the card is the only thing in focus.
          BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 14 * curved.value, sigmaY: 14 * curved.value),
            child: ColoredBox(color: DsColors.ink.withValues(alpha: 0.55 * curved.value)),
          ),
          Opacity(
            opacity: curved.value,
            child: Transform.translate(
              offset: Offset(0, 40 * (1 - curved.value)),
              child: Transform.scale(scale: 0.92 + 0.08 * curved.value, child: child),
            ),
          ),
        ],
      ),
    );
  }
}

class _JoinCardPage extends StatefulWidget {
  const _JoinCardPage({required this.face});

  final JoinFace face;

  @override
  State<_JoinCardPage> createState() => _JoinCardPageState();
}

/// The card turns through three faces: what you reached for → sign in → you're in.
class _JoinCardPageState extends State<_JoinCardPage> with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(vsync: this, upperBound: 2, duration: const Duration(milliseconds: 720));
  final AuthController _auth = AuthController();
  AuthUser? _done;
  Timer? _flipTimer;

  @override
  void initState() {
    super.initState();
    _auth.addListener(_onAuth);
    // Let the guest see what they picked, then turn it over.
    _flipTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) _turn.animateTo(1, curve: Curves.easeInOutCubic);
    });
  }

  @override
  void dispose() {
    _flipTimer?.cancel();
    _auth
      ..removeListener(_onAuth)
      ..dispose();
    _turn.dispose();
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
    await _turn.animateTo(2, curve: Curves.easeInOutCubic);
    await Future<void>.delayed(const Duration(milliseconds: 1300));
    if (mounted) Navigator.of(context).pop(user);
  }

  void _close() {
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
    // On the "you're in" face the controls fade away; only the moment stays.
    final celebrating = _done != null;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        resizeToAvoidBottomInset: true,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              children: [
                IgnorePointer(
                  ignoring: celebrating,
                  child: AnimatedOpacity(
                    opacity: celebrating ? 0 : 1,
                    duration: const Duration(milliseconds: 200),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: GlassCircle(
                        icon: onCode ? LucideIcons.arrowLeft : LucideIcons.x,
                        label: onCode ? 'Back' : 'Close',
                        onTap: _close,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440, maxHeight: 600),
                      child: AnimatedBuilder(
                        animation: _turn,
                        builder: (context, _) {
                          final angle = _turn.value * math.pi;
                          final Widget face;
                          var shown = angle;
                          if (angle < math.pi / 2) {
                            face = _Front(face: widget.face);
                          } else if (angle < 3 * math.pi / 2) {
                            face = _Back(auth: _auth, onPickCountry: _pickCountry, face: widget.face);
                            shown = angle - math.pi;
                          } else {
                            face = _Success(user: _done);
                            shown = angle - 2 * math.pi;
                          }
                          // Lift the card a little mid-turn, like a hand flipping it.
                          final lift = math.sin(_turn.value % 1 * math.pi);
                          return Transform(
                            alignment: Alignment.center,
                            transform: Matrix4.identity()
                              ..setEntry(3, 2, 0.0011)
                              ..scaleByDouble(1 - 0.06 * lift, 1 - 0.06 * lift, 1, 1)
                              ..rotateY(shown),
                            child: _CardShell(child: face),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                if (onCode) ...[
                  const SizedBox(height: 14),
                  // Kept in the layout while it fades so the card does not jump mid-flip.
                  IgnorePointer(
                    ignoring: celebrating,
                    child: AnimatedOpacity(
                      opacity: celebrating ? 0 : 1,
                      duration: const Duration(milliseconds: 200),
                      child: DsButton(
                        'Join',
                        style: DsButtonStyle.brand,
                        expand: true,
                        loading: _auth.state.busy == AuthBusy.verifyingCode,
                        onTap: _auth.canSubmitCode ? _auth.verifyCode : null,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CardShell extends StatelessWidget {
  const _CardShell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(DsRadius.sheet),
        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 40, spreadRadius: -8, offset: Offset(0, 24))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(DsRadius.sheet),
        child: SizedBox.expand(child: child),
      ),
    );
  }
}

/// Front: the plan (or place in the app) the guest reached for, as a ticket.
class _Front extends StatelessWidget {
  const _Front({required this.face});

  final JoinFace face;

  @override
  Widget build(BuildContext context) {
    final hasPhoto = face.photo != null;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (hasPhoto)
          DsPhoto(face.photo, category: face.category)
        else
          const DecoratedBox(decoration: BoxDecoration(gradient: DsGradients.brandWide)),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x00000000), Color(0x22000000), Color(0xCC0B0B0F)],
              stops: [0, 0.45, 1],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(26),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(DsRadius.pill)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(face.icon, size: 14, color: Colors.white),
                    const SizedBox(width: 6),
                    Text(face.eyebrow.toUpperCase(), style: DsText.eyebrow.c(Colors.white)),
                  ],
                ),
              ),
              const Spacer(),
              Text(face.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: DsText.title1.c(Colors.white)),
              const SizedBox(height: 10),
              Text(face.line, maxLines: 2, overflow: TextOverflow.ellipsis, style: DsText.callout.c(Colors.white.withValues(alpha: 0.85))),
              const SizedBox(height: 22),
              const _Perforation(),
            ],
          ),
        ),
      ],
    );
  }
}

/// A ticket's tear line, the hint that this card becomes your pass.
class _Perforation extends StatelessWidget {
  const _Perforation();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (_, c) {
        final n = (c.maxWidth / 12).floor();
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [for (var i = 0; i < n; i++) Container(width: 6, height: 2, color: Colors.white.withValues(alpha: 0.45))],
        );
      },
    );
  }
}

/// Back: the number and the code, nothing else.
class _Back extends StatelessWidget {
  const _Back({required this.auth, required this.onPickCountry, required this.face});

  final AuthController auth;
  final VoidCallback onPickCountry;
  final JoinFace face;

  @override
  Widget build(BuildContext context) {
    final onCode = auth.state.stage == AuthStage.otpVerify;
    return ColoredBox(
      color: DsColors.card,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 6),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          switchInCurve: Curves.easeOutCubic,
          child: onCode
              ? AuthOtpPanel(key: const ValueKey('code'), auth: auth)
              : AuthChoicePanel(
                  key: const ValueKey('phone'),
                  auth: auth,
                  isIos: Theme.of(context).platform == TargetPlatform.iOS,
                  onPickCountry: onPickCountry,
                  eyebrow: face.eyebrow,
                  title: 'One tap from in',
                  subtitle: 'Your number is your NYTO account. We’ll text you a code. No passwords, ever.',
                  phoneOnly: true,
                ),
        ),
      ),
    );
  }
}

/// Last face: a quiet "you're in" before the card hands you back.
class _Success extends StatefulWidget {
  const _Success({required this.user});

  final AuthUser? user;

  @override
  State<_Success> createState() => _SuccessState();
}

class _SuccessState extends State<_Success> with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 520))..forward();

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.user?.firstName?.trim();
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: DsGradients.brand),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ScaleTransition(
              scale: CurvedAnimation(parent: _pop, curve: Curves.elasticOut),
              child: Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), shape: BoxShape.circle),
                child: const Icon(LucideIcons.check, color: Colors.white, size: 40),
              ),
            ),
            const SizedBox(height: 22),
            Text(name == null || name.isEmpty ? 'You’re in' : 'You’re in, $name', style: DsText.title1.c(Colors.white)),
            const SizedBox(height: 8),
            Text('Taking you back to where you were', style: DsText.callout.c(Colors.white.withValues(alpha: 0.85))),
          ],
        ),
      ),
    );
  }
}
