import 'dart:async';

import 'package:flutter/material.dart';
import 'package:nyto_app/core/navigation/app_navigator.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/app/session.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/features/profile/interests_sheet.dart';
import 'package:nyto_app/core/auth/providers/facebook_auth.dart';
import 'package:nyto_app/core/auth/providers/google_auth.dart';
import 'package:nyto_app/core/kyc/kyc_session.dart';
import 'package:nyto_app/core/theme/ds_mode.dart';
import 'package:nyto_app/core/prefs/city_prefs.dart';
import 'package:nyto_app/core/profile/profile_name.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/host/host_plan_screen.dart';
import 'package:nyto_app/features/host/organizer_panel.dart';
import 'package:nyto_app/features/splash/live_city_opening.dart';
import 'package:nyto_app/features/splash/splash_screen.dart';
import 'package:nyto_app/features/passes/data/passes_models.dart';
import 'package:nyto_app/features/profile/plan_passport.dart';
import 'package:nyto_app/features/profile/profile_widgets.dart';
import 'package:nyto_app/features/settings/area_settings_screen.dart';
import 'package:nyto_app/features/settings/help_center_screen.dart';
import 'package:nyto_app/features/settings/help_topic_screen.dart';
import 'package:nyto_app/features/settings/language_settings_screen.dart';
import 'package:nyto_app/features/settings/login_security_screen.dart';
import 'package:nyto_app/features/settings/notification_preferences_screen.dart';
import 'package:nyto_app/features/settings/open_ticket_sheet.dart';
import 'package:nyto_app/features/settings/rate_app_sheet.dart';
import 'package:nyto_app/features/settings/settings_chrome.dart' show openSettingsPage;
import 'package:nyto_app/features/verification/verify_identity_hub_screen.dart';
import 'package:share_plus/share_plus.dart';

/// Keep in step with `version:` in pubspec.yaml.
const String _appVersion = '1.0.0';

const String _inviteText =
    'Come out with me on NYTO: small groups, real plans and good company in '
    'Hyderabad, all arranged. Get the NYTO app to book a spot.';

/// Profile tab (redesign): who you are to your group, your record, and every
/// account, preference and help entry point.
class ProfileTab extends StatefulWidget {
  const ProfileTab({super.key, this.active = false, this.onCityChanged});

  final bool active;

  /// Called with the selected area id when location changes.
  final ValueChanged<String>? onCityChanged;

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _Me {
  const _Me({
    required this.name,
    required this.energy,
    required this.oneLiner,
    required this.authProvider,
    required this.verification,
    this.interests = const [],
  });

  final String? name;
  final String? energy;
  final String? oneLiner;
  final String? authProvider;
  final String? verification;
  final List<String> interests;

  _Me copyWith({String? name, String? oneLiner, List<String>? interests}) => _Me(
    name: name ?? this.name,
    energy: energy,
    oneLiner: oneLiner ?? this.oneLiner,
    authProvider: authProvider,
    verification: verification,
    interests: interests ?? this.interests,
  );

  static String? _text(Object? raw) {
    if (raw is! String) return null;
    final v = raw.trim();
    return v.isEmpty ? null : v;
  }

  factory _Me.fromJson(Map user) => _Me(
    name: ProfileName.real(_text(user['firstName'])) ?? ProfileName.real(_text(user['fullName'])),
    energy: _text(user['socialEnergy']),
    oneLiner: _text(user['tableOneLiner']),
    authProvider: _text(user['authProvider'])?.toUpperCase(),
    verification: _text(user['verificationStatus'])?.toUpperCase(),
    interests: user['interests'] is List ? (user['interests'] as List).whereType<String>().toList(growable: false) : const [],
  );
}

class _ProfileTabState extends State<ProfileTab> {
  _Me? _me;
  ProfileStats? _stats;
  PlanPassport? _passport;
  String? _error;
  String _area = LocationPrefs.allAreas;
  String _language = 'English';
  bool _verifiedLocally = false;
  String _localVerifyLabel = 'Not verified';
  bool _loggingOut = false;

  /// 0 = Personal, 1 = Organizer.
  int _mode = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ProfileTab old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _load(silent: true);
  }

  Future<void> _load({bool silent = false}) async {
    final area = await LocationPrefs.loadArea();
    if (mounted) setState(() => _area = area);
    try {
      // The passport is extra: if it fails, the rest of Profile still loads.
      unawaited(
        passesRepository.passport().then(
          (p) => mounted ? setState(() => _passport = p) : null,
          onError: (_) => mounted && _passport == null ? setState(() => _passport = PlanPassport.empty) : null,
        ),
      );
      final results = await Future.wait<Object>([authApi.me(), passesRepository.stats()]);
      final json = results[0] as Map<String, dynamic>;
      final user = json['user'];
      if (user is! Map) throw ApiException('NYTO sent back an empty profile. Try again.');
      final me = _Me.fromJson(user);
      if (me.verification == 'APPROVED') await KycSession.markServerApproved();
      // A name typed during onboarding while offline lives only on this
      // phone: send it up once, so the group sees it too.
      var shown = me;
      if (me.name == null) {
        final local = await ProfileName.loadLocal();
        if (local != null) {
          shown = me.copyWith(name: local);
          unawaited(ProfileName.save(local).then((_) {}, onError: (_) {}));
        }
      }
      if (!mounted) return;
      setState(() {
        _me = shown;
        _stats = results[1] as ProfileStats;
        _error = null;
      });
    } catch (e) {
      // Offline: show the local name and verification, keep the rest blank.
      final local = await ProfileName.loadLocal();
      final verified = await KycSession.isVerified();
      final label = await KycSession.statusLabel();
      if (!mounted) return;
      setState(() {
        _verifiedLocally = verified;
        _localVerifyLabel = label;
        _me ??= _Me(name: local, energy: null, oneLiner: null, authProvider: null, verification: null);
        if (!silent) {
          _error = switch (e) {
            ApiException(:final message) => message,
            TimeoutException() => 'The connection is slow. Pull down to try again.',
            _ => 'Couldn’t reach NYTO. Pull down to try again.',
          };
        }
      });
    }
  }

  // ── Derived ────────────────────────────────────────────────────────────

  bool get _verified => _me?.verification == 'APPROVED' || (_me?.verification == null && _verifiedLocally);

  String get _verifyStatus => switch (_me?.verification) {
    'APPROVED' => 'Verified',
    'SUBMITTED' => 'In review. We’ll update you here.',
    'REJECTED' => 'Not approved. Try again.',
    null => _localVerifyLabel,
    _ => 'Not verified',
  };

  String? get _energyLabel => switch (_me?.energy) {
    'introverted' => 'Introvert',
    'ambiverted' => 'Ambivert',
    'extroverted' => 'Extrovert',
    _ => null,
  };

  String get _signInLabel => switch (_me?.authProvider) {
    'GOOGLE' => 'Signed in with Google',
    'APPLE' => 'Signed in with Apple',
    'FACEBOOK' => 'Signed in with Facebook',
    'EMAIL' => 'Signed in with an email code',
    'PHONE' => 'Signed in with a phone code',
    _ => 'How you sign in, delete account',
  };

  // ── Actions ────────────────────────────────────────────────────────────

  Future<void> _editName() async {
    final saved = await _TextEditSheet.show(
      context,
      title: 'Your first name',
      subtitle: 'This is how your group sees you.',
      initial: _me?.name ?? '',
      hint: 'First name',
      maxLength: 40,
      minLength: 2,
      save: ProfileName.save,
    );
    if (saved == null || !mounted) return;
    setState(() => _me = _me?.copyWith(name: saved));
    showDsToast(context, 'Name saved', icon: LucideIcons.check);
  }

  Future<void> _editOneLiner() async {
    final saved = await _TextEditSheet.show(
      context,
      title: 'Your vibe one-liner',
      subtitle: 'Your group sees this in “Who’s going” before the plan.',
      initial: _me?.oneLiner ?? '',
      hint: 'New in the city, into long dinners',
      maxLength: 80,
      minLength: 2,
      save: (text) async {
        final json = await authApi.updateMe({'tableOneLiner': text});
        final user = json['user'];
        return user is Map && user['tableOneLiner'] is String ? (user['tableOneLiner'] as String).trim() : text;
      },
    );
    if (saved == null || !mounted) return;
    setState(() => _me = _me?.copyWith(oneLiner: saved));
    showDsToast(context, 'One-liner saved', icon: LucideIcons.check);
  }

  Future<void> _editInterests() async {
    final saved = await InterestsSheet.show(context, current: _me?.interests ?? const []);
    if (saved == null || !mounted) return;
    setState(() => _me = _me?.copyWith(interests: saved));
    showDsToast(context, 'Interests saved. Explore will follow them.', icon: LucideIcons.check);
  }

  String get _interestsLabel {
    final n = _me?.interests.length ?? 0;
    return n == 0 ? 'Pick what you love' : '$n picked · shapes “For your vibe”';
  }

  Future<void> _openVerify() async {
    await openSettingsPage<void>(context, const VerifyIdentityHubScreen());
    if (mounted) await _load(silent: true);
  }

  Future<void> _openLocation() async {
    final next = await openSettingsPage<String>(context, AreaSettingsScreen(selectedArea: _area));
    if (next == null || !mounted) return;
    await LocationPrefs.saveArea(next);
    if (!mounted) return;
    setState(() => _area = next);
    widget.onCityChanged?.call(next);
  }

  Future<void> _openLanguage() async {
    final next = await openSettingsPage<String>(context, LanguageSettingsScreen(selected: _language));
    if (next != null && mounted) setState(() => _language = next);
  }

  Future<void> _invite() async {
    try {
      await SharePlus.instance.share(ShareParams(text: _inviteText, subject: 'Come out with me on NYTO'));
    } catch (_) {
      if (mounted) showDsToast(context, 'Couldn’t open sharing. Try again.', icon: LucideIcons.circleAlert);
    }
  }

  Future<void> _confirmLogOut() async {
    if (_loggingOut) return;
    final ok = await showDsSheet<bool>(
      context,
      title: 'Log out of NYTO?',
      subtitle: 'Your passes and chats stay put. Sign back in any time.',
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DsButton('Log out', icon: LucideIcons.logOut, style: DsButtonStyle.danger, onTap: () => Navigator.pop(ctx, true)),
          const SizedBox(height: 10),
          DsButton('Stay signed in', style: DsButtonStyle.soft, onTap: () => Navigator.pop(ctx, false)),
        ],
      ),
    );
    if (ok == true) await _logOut();
  }

  Future<void> _logOut() async {
    setState(() => _loggingOut = true);
    try {
      // Clear provider sessions too, so the next sign-in re-prompts instead
      // of silently reusing whoever was signed in before.
      await NytoGoogleAuth.signOut();
      await NytoFacebookAuth.signOut();
      await NytoSession.signOut();
    } catch (_) {
      if (!mounted) return;
      setState(() => _loggingOut = false);
      showDsToast(context, 'Couldn’t log out. Try again.', icon: LucideIcons.circleAlert);
      return;
    }
    // Not gated on `mounted`: signing out turns this tab into a guest
    // placeholder, so route through the app navigator instead.
    await AppNavigator.resetTo(const SessionResume(guest: true));
  }

  // ── Completeness ───────────────────────────────────────────────────────

  /// What's still missing, in the order worth doing it.
  List<({String label, IconData icon, Future<void> Function() action})> get _missing => [
    if (_me?.name == null) (label: 'Add your first name', icon: LucideIcons.userRound, action: _editName),
    if ((_me?.interests ?? const []).isEmpty) (label: 'Pick what you’re into', icon: LucideIcons.heart, action: _editInterests),
    if (_me?.oneLiner == null) (label: 'Write your one-liner', icon: LucideIcons.quote, action: _editOneLiner),
    if (!_verified) (label: 'Verify your identity', icon: LucideIcons.shieldCheck, action: _openVerify),
  ];

  double get _strength => (4 - _missing.length) / 4;

  /// The settings page reads this state; bumping the tick rebuilds it after
  /// an edit (language, area, verification) while it is open.
  final _tick = ValueNotifier<int>(0);

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _tick.value++;
  }

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  Future<void> _openSettings() => openSettingsPage<void>(
    context,
    ValueListenableBuilder<int>(
      valueListenable: _tick,
      builder: (_, _, _) => _SettingsPage(owner: this),
    ),
  );

  // ── Build ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final me = _me;
    final missing = _missing;
    return ColoredBox(
      color: DsColors.canvas,
      child: RefreshIndicator(
        color: DsColors.terracotta,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 120),
          children: [
            ProfileHero(
              name: me?.name,
              verified: _verified,
              place: LocationPrefs.profileSubtitle(_area),
              energy: _energyLabel,
              oneLiner: me?.oneLiner,
              strength: me == null ? 0 : _strength,
              mode: _mode,
              onMode: (i) => setState(() => _mode = i),
              onSettings: _openSettings,
              onEditName: _editName,
              onEditOneLiner: _editOneLiner,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
              child: _mode == 1
                  ? const OrganizerPanel()
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_error != null) ...[_ErrorStrip(message: _error!, onRetry: _load), const SizedBox(height: 14)],
                        ProfileStatsStrip(stats: _stats, peopleMet: _passport?.peopleMet),
                        if (me != null && missing.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          ProfileStrengthCard(
                            strength: _strength,
                            next: missing.first.label,
                            icon: missing.first.icon,
                            onTap: missing.first.action,
                          ),
                        ],
                        const SizedBox(height: 28),
                        ProfileVibe(interests: me?.interests ?? const [], onEdit: _editInterests),
                        const SizedBox(height: 28),
                        ProfileMemories(passport: _passport),
                        const SizedBox(height: 28),
                        const ProfileSectionHeader(title: 'Quick actions'),
                        const SizedBox(height: 12),
                        ProfileQuickActions(
                          onHost: () => HostPlanScreen.open(context),
                          onInvite: _invite,
                          onHelp: () => openSettingsPage<void>(context, const HelpCenterScreen()),
                        ),
                        const SizedBox(height: 32),
                        const _VersionMark(),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Settings ───────────────────────────────────────────────────────────────

/// Everything that is a setting rather than part of who you are: account,
/// preferences, help, log out. Opened from the gear on Profile.
class _SettingsPage extends StatelessWidget {
  const _SettingsPage({required this.owner});

  final _ProfileTabState owner;

  @override
  Widget build(BuildContext context) {
    final o = owner;
    final me = o._me;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: DsSystemUi.onLight,
      child: Scaffold(
        backgroundColor: DsColors.canvas,
        body: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              Row(
                children: [
                  Semantics(
                    button: true,
                    label: 'Back',
                    excludeSemantics: true,
                    child: NytoPressable(
                      onTap: () => Navigator.of(context).maybePop(),
                      scale: 0.92,
                      child: Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: DsColors.card,
                          shape: BoxShape.circle,
                          border: Border.all(color: DsColors.border),
                        ),
                        child: Icon(LucideIcons.arrowLeft, size: 20, color: DsColors.ink),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Semantics(header: true, child: Text('Settings', style: DsText.title2)),
                ],
              ),
              const SizedBox(height: 20),
              _AccountCard(
                name: me?.name,
                signIn: o._signInLabel,
                verified: o._verified,
                onTap: () => openSettingsPage<void>(context, const LoginSecurityScreen()),
              ),
              const SizedBox(height: 22),
              Padding(
                padding: const EdgeInsets.only(left: 6, bottom: 8),
                child: Text('APPEARANCE', style: DsText.eyebrow.copyWith(fontSize: 11, color: DsColors.muted)),
              ),
              const _AppearancePicker(),
              const SizedBox(height: 22),
              _Section('Account', [
                _Row(
                  icon: o._verified ? LucideIcons.shieldCheck : LucideIcons.shield,
                  tint: DsColors.emerald,
                  label: 'Identity verification',
                  subtitle: o._verifyStatus,
                  accent: o._verified ? DsColors.emeraldDeep : null,
                  onTap: o._openVerify,
                ),
                _Row(
                  icon: LucideIcons.lock,
                  tint: DsColors.violet,
                  label: 'Login & security',
                  subtitle: 'Sign-in method, delete account',
                  onTap: () => openSettingsPage<void>(context, const LoginSecurityScreen()),
                ),
              ]),
              _Section('Preferences', [
                _Row(
                  icon: LucideIcons.heart,
                  tint: DsColors.magenta,
                  label: 'Your interests',
                  subtitle: o._interestsLabel,
                  onTap: o._editInterests,
                ),
                _Row(
                  icon: LucideIcons.mapPin,
                  tint: DsColors.terracotta,
                  label: 'Location',
                  subtitle: LocationPrefs.profileSubtitle(o._area),
                  onTap: o._openLocation,
                ),
                _Row(icon: LucideIcons.languages, tint: DsColors.cobalt, label: 'App language', value: o._language, onTap: o._openLanguage),
                _Row(
                  icon: LucideIcons.bell,
                  tint: DsColors.amber,
                  label: 'Notifications',
                  subtitle: 'Choices saved on this device',
                  onTap: () => openSettingsPage<void>(context, const NotificationPreferencesScreen()),
                ),
              ]),
              _Section('Help & feedback', [
                _Row(
                  icon: LucideIcons.lifeBuoy,
                  tint: DsColors.cobalt,
                  label: 'Help Center',
                  subtitle: 'Answers to common questions',
                  onTap: () => openSettingsPage<void>(context, const HelpCenterScreen()),
                ),
                _Row(
                  icon: LucideIcons.bookOpen,
                  tint: DsColors.violet,
                  label: 'How NYTO works',
                  subtitle: 'Booking, chats and the plan itself',
                  onTap: () => openSettingsPage<void>(
                    context,
                    HelpTopicScreen(title: HelpTopics.gettingStarted, articles: HelpTopics.articlesFor(HelpTopics.gettingStarted)),
                  ),
                ),
                _Row(
                  icon: LucideIcons.messageSquare,
                  tint: DsColors.emerald,
                  label: 'Contact NYTO',
                  subtitle: 'Send the team a message',
                  onTap: () => showOpenTicketSheet(context),
                ),
                _Row(icon: LucideIcons.star, tint: DsColors.amber, label: 'Rate the app', onTap: () => showRateAppSheet(context)),
              ]),
              const SizedBox(height: 4),
              DsButton(
                o._loggingOut ? 'Logging out' : 'Log out',
                icon: LucideIcons.logOut,
                style: DsButtonStyle.outline,
                expand: true,
                loading: o._loggingOut,
                onTap: o._confirmLogOut,
              ),
              const SizedBox(height: 28),
              const _VersionMark(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Whose account this is, at the top of Settings.
class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.name, required this.signIn, required this.verified, required this.onTap});

  final String? name;
  final String signIn;
  final bool verified;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final initial = (name == null || name!.isEmpty) ? '?' : name!.characters.first.toUpperCase();
    return DsCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: const BoxDecoration(shape: BoxShape.circle, gradient: DsGradients.brandWide),
            child: Text(initial, style: DsText.title3.copyWith(color: Colors.white, height: 1)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(name ?? 'Your account', maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.headline),
                    ),
                    if (verified) ...[const SizedBox(width: 6), const Icon(LucideIcons.badgeCheck, size: 16, color: DsColors.emerald)],
                  ],
                ),
                const SizedBox(height: 3),
                Text(signIn, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.caption),
              ],
            ),
          ),
          Icon(LucideIcons.chevronRight, size: 18, color: DsColors.faint),
        ],
      ),
    );
  }
}

/// Light · Dark · Match phone, each a tiny preview of the screen it gives.
class _AppearancePicker extends StatelessWidget {
  const _AppearancePicker();

  @override
  Widget build(BuildContext context) {
    final current = DsMode.appearance;
    return Row(
      children: [
        for (final (i, a) in DsAppearance.values.indexed) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: _AppearanceOption(appearance: a, selected: a == current),
          ),
        ],
      ],
    );
  }
}

class _AppearanceOption extends StatelessWidget {
  const _AppearanceOption({required this.appearance, required this.selected});

  final DsAppearance appearance;
  final bool selected;

  String get _label => switch (appearance) {
    DsAppearance.light => 'Light',
    DsAppearance.dark => 'Dark',
    DsAppearance.system => 'Auto',
  };

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: appearance == DsAppearance.system ? 'Match the phone appearance' : '$_label appearance',
    excludeSemantics: true,
    child: NytoPressable(
      onTap: () {
        if (selected) return;
        HapticFeedback.selectionClick();
        DsMode.choose(appearance);
      },
      scale: 0.96,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
        decoration: BoxDecoration(
          color: DsColors.card,
          borderRadius: BorderRadius.circular(DsRadius.lg),
          border: Border.all(color: selected ? DsColors.terracotta : DsColors.border, width: selected ? 2 : 1),
        ),
        child: Column(
          children: [
            AspectRatio(
              aspectRatio: 1.25,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: switch (appearance) {
                  DsAppearance.light => const _MiniScreen(dark: false),
                  DsAppearance.dark => const _MiniScreen(dark: true),
                  DsAppearance.system => const Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: _MiniScreen(dark: false)),
                      Expanded(child: _MiniScreen(dark: true)),
                    ],
                  ),
                },
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? DsColors.terracotta : Colors.transparent,
                    border: Border.all(color: selected ? DsColors.terracotta : DsColors.borderStrong, width: 1.5),
                  ),
                  child: selected ? const Icon(LucideIcons.check, size: 10, color: Colors.white) : null,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(_label, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.labelSm),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// A tiny drawing of a NYTO screen in one mode.
class _MiniScreen extends StatelessWidget {
  const _MiniScreen({required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    final bg = dark ? const Color(0xFF0B0B10) : const Color(0xFFFAF7F2);
    final card = dark ? const Color(0xFF1C1C24) : const Color(0xFFFFFFFF);
    final line = dark ? const Color(0xFF34343F) : const Color(0xFFE5DED1);
    return ColoredBox(
      color: bg,
      child: Padding(
        padding: const EdgeInsets.all(7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 26,
              height: 5,
              decoration: BoxDecoration(color: line, borderRadius: BorderRadius.circular(3)),
            ),
            const SizedBox(height: 5),
            Expanded(
              child: Container(
                decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(6)),
                padding: const EdgeInsets.all(5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(gradient: DsGradients.brand, borderRadius: BorderRadius.circular(4)),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      width: 30,
                      height: 4,
                      decoration: BoxDecoration(color: line, borderRadius: BorderRadius.circular(2)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VersionMark extends StatelessWidget {
  const _VersionMark();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'NYTO version $_appVersion',
    excludeSemantics: true,
    child: Column(
      children: [
        const Image(image: AssetImage('assets/brand/nyto_icon_ring_only.png'), width: 28, height: 28),
        const SizedBox(height: 6),
        Text('NYTO $_appVersion · Made in Hyderabad', style: DsText.micro.c(DsColors.faint)),
      ],
    ),
  );
}

// ── Pieces ─────────────────────────────────────────────────────────────────

class _ErrorStrip extends StatelessWidget {
  const _ErrorStrip({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
    decoration: BoxDecoration(color: DsColors.dangerSoft, borderRadius: BorderRadius.circular(14)),
    child: Row(
      children: [
        const Icon(LucideIcons.wifiOff, size: 16, color: DsColors.danger),
        const SizedBox(width: 10),
        Expanded(child: Text(message, style: DsText.caption.c(DsColors.ink2))),
        TextButton(
          onPressed: onRetry,
          child: Text('Retry', style: DsText.labelSm.c(DsColors.danger)),
        ),
      ],
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.rows);
  final String title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 8),
          child: Text(title.toUpperCase(), style: DsText.eyebrow.copyWith(fontSize: 11, color: DsColors.muted)),
        ),
        DsCard(
          padding: EdgeInsets.zero,
          clip: true,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[if (i > 0) Divider(height: 1, indent: 60, color: DsColors.border), rows[i]],
            ],
          ),
        ),
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.onTap, this.subtitle, this.value, this.accent, this.tint});
  final IconData icon;

  /// Colour of the icon tile.
  final Color? tint;
  final String label;
  final String? subtitle;
  final String? value;
  final Color? accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () {
      HapticFeedback.selectionClick();
      onTap();
    },
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: tint == null ? DsColors.cream : tint!.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 17, color: tint ?? accent ?? DsColors.ink2),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: DsText.label),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.caption.c(accent ?? DsColors.muted)),
                ],
              ],
            ),
          ),
          if (value != null) ...[Text(value!, style: DsText.caption), const SizedBox(width: 4)],
          Icon(LucideIcons.chevronRight, size: 18, color: DsColors.faint),
        ],
      ),
    ),
  );
}

/// One-field edit sheet that saves before closing. Pops with the saved text.
class _TextEditSheet extends StatefulWidget {
  const _TextEditSheet({required this.initial, required this.hint, required this.maxLength, required this.minLength, required this.save});

  final String initial;
  final String hint;
  final int maxLength;
  final int minLength;
  final Future<String> Function(String) save;

  static Future<String?> show(
    BuildContext context, {
    required String title,
    required String subtitle,
    required String initial,
    required String hint,
    required int maxLength,
    required int minLength,
    required Future<String> Function(String) save,
  }) => showDsSheet<String>(
    context,
    title: title,
    subtitle: subtitle,
    builder: (_) => _TextEditSheet(initial: initial, hint: hint, maxLength: maxLength, minLength: minLength, save: save),
  );

  @override
  State<_TextEditSheet> createState() => _TextEditSheetState();
}

class _TextEditSheetState extends State<_TextEditSheet> {
  late final _c = TextEditingController(text: widget.initial);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = _c.text.trim();
    if (text.length < widget.minLength) {
      setState(() => _error = 'Write at least ${widget.minLength} characters.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await widget.save(text);
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e is ApiException ? e.message : 'Couldn’t save. Check your connection and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        decoration: BoxDecoration(
          color: DsColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _error != null ? DsColors.danger : DsColors.border),
        ),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: TextField(
          controller: _c,
          autofocus: true,
          enabled: !_saving,
          maxLength: widget.maxLength,
          maxLines: widget.maxLength > 40 ? 3 : 1,
          minLines: 1,
          textCapitalization: TextCapitalization.sentences,
          style: DsText.body.copyWith(color: DsColors.ink),
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          onSubmitted: (_) => _save(),
          decoration: InputDecoration(
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            hintText: widget.hint,
            hintStyle: DsText.body.copyWith(color: DsColors.faint),
          ),
        ),
      ),
      if (_error != null) ...[const SizedBox(height: 8), Text(_error!, style: DsText.caption.c(DsColors.danger))],
      const SizedBox(height: 14),
      DsButton('Save', style: DsButtonStyle.ink, expand: true, loading: _saving, onTap: _saving ? null : _save),
    ],
  );
}
