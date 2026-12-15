import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/app/session.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/features/profile/interests_sheet.dart';
import 'package:nyto_app/core/auth/providers/facebook_auth.dart';
import 'package:nyto_app/core/auth/providers/google_auth.dart';
import 'package:nyto_app/core/kyc/kyc_session.dart';
import 'package:nyto_app/core/prefs/city_prefs.dart';
import 'package:nyto_app/core/profile/profile_name.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/host/host_plan_screen.dart';
import 'package:nyto_app/features/host/organizer_panel.dart';
import 'package:nyto_app/features/auth/welcome_screen.dart';
import 'package:nyto_app/features/passes/data/passes_models.dart';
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
    if (!mounted) return;
    Navigator.of(
      context,
      rootNavigator: true,
    ).pushAndRemoveUntil(MaterialPageRoute<void>(builder: (_) => const WelcomeScreen()), (_) => false);
  }

  // ── Build ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final me = _me;
    return ColoredBox(
      color: DsColors.canvas,
      child: RefreshIndicator(
        color: DsColors.terracotta,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Semantics(header: true, child: Text('Profile', style: DsText.title1)),
            ),
            const SizedBox(height: 14),
            DsSegmented(items: const ['Personal', 'Organizer'], index: _mode, onChanged: (i) => setState(() => _mode = i)),
            const SizedBox(height: 14),
            if (_mode == 1)
              const OrganizerPanel()
            else ...[
              if (me == null)
                const DsCard(child: Column(children: [DsSkeleton(height: 56, radius: 16), SizedBox(height: 14), DsSkeleton(height: 40)]))
              else
                _IdentityCard(
                  name: me.name,
                  verified: _verified,
                  place: LocationPrefs.profileSubtitle(_area),
                  energy: _energyLabel,
                  stats: _stats,
                  oneLiner: me.oneLiner,
                  onEditName: _editName,
                  onEditOneLiner: _editOneLiner,
                  onVerify: _openVerify,
                ),
              if (_error != null) ...[const SizedBox(height: 10), _ErrorStrip(message: _error!, onRetry: _load)],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _StatTile(
                      icon: LucideIcons.ticket,
                      tone: DsColors.ink,
                      value: _stats?.outingsAttended,
                      label: 'Outings attended',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _StatTile(icon: LucideIcons.flame, tone: DsColors.terracotta, value: _stats?.streak, label: 'Outing streak'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const _HostCard(),
              const SizedBox(height: 22),
              _Section('Account', [
                _Row(
                  icon: _verified ? LucideIcons.shieldCheck : LucideIcons.shield,
                  label: 'Identity verification',
                  subtitle: _verifyStatus,
                  accent: _verified ? DsColors.emeraldDeep : null,
                  onTap: _openVerify,
                ),
                _Row(
                  icon: LucideIcons.lock,
                  label: 'Login & security',
                  subtitle: _signInLabel,
                  onTap: () => openSettingsPage<void>(context, const LoginSecurityScreen()),
                ),
              ]),
              _Section('Preferences', [
                _Row(icon: LucideIcons.heart, label: 'Your interests', subtitle: _interestsLabel, onTap: _editInterests),
                _Row(icon: LucideIcons.mapPin, label: 'Location', subtitle: LocationPrefs.profileSubtitle(_area), onTap: _openLocation),
                _Row(icon: LucideIcons.languages, label: 'App language', value: _language, onTap: _openLanguage),
                _Row(
                  icon: LucideIcons.bell,
                  label: 'Notifications',
                  subtitle: 'Choices saved on this device',
                  onTap: () => openSettingsPage<void>(context, const NotificationPreferencesScreen()),
                ),
              ]),
              _Section('Help & feedback', [
                _Row(
                  icon: LucideIcons.lifeBuoy,
                  label: 'Help Center',
                  subtitle: 'Answers to common questions',
                  onTap: () => openSettingsPage<void>(context, const HelpCenterScreen()),
                ),
                _Row(
                  icon: LucideIcons.bookOpen,
                  label: 'How NYTO works',
                  subtitle: 'Booking, chats and the plan itself',
                  onTap: () => openSettingsPage<void>(
                    context,
                    HelpTopicScreen(title: HelpTopics.gettingStarted, articles: HelpTopics.articlesFor(HelpTopics.gettingStarted)),
                  ),
                ),
                _Row(
                  icon: LucideIcons.messageSquare,
                  label: 'Contact NYTO',
                  subtitle: 'Send the team a message',
                  onTap: () => showOpenTicketSheet(context),
                ),
                _Row(icon: LucideIcons.userPlus, label: 'Invite friends', subtitle: 'Share NYTO with someone', onTap: _invite),
                _Row(icon: LucideIcons.heart, label: 'Rate the app', onTap: () => showRateAppSheet(context)),
              ]),
              DsButton(
                _loggingOut ? 'Logging out' : 'Log out',
                icon: LucideIcons.logOut,
                style: DsButtonStyle.outline,
                expand: true,
                loading: _loggingOut,
                onTap: _confirmLogOut,
              ),
              const SizedBox(height: 24),
              Semantics(
                label: 'NYTO version $_appVersion',
                excludeSemantics: true,
                child: Column(
                  children: [
                    const Image(image: AssetImage('assets/brand/nyto_icon_ring_only.png'), width: 32, height: 32),
                    const SizedBox(height: 6),
                    Text('NYTO $_appVersion · Made in Hyderabad', style: DsText.micro.c(DsColors.faint)),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Pieces ─────────────────────────────────────────────────────────────────

class _IdentityCard extends StatelessWidget {
  const _IdentityCard({
    required this.name,
    required this.verified,
    required this.place,
    required this.energy,
    required this.stats,
    required this.oneLiner,
    required this.onEditName,
    required this.onEditOneLiner,
    required this.onVerify,
  });

  final String? name;
  final bool verified;
  final String place;
  final String? energy;
  final ProfileStats? stats;
  final String? oneLiner;
  final VoidCallback onEditName;
  final VoidCallback onEditOneLiner;
  final VoidCallback onVerify;

  @override
  Widget build(BuildContext context) {
    final display = name ?? 'Add your name';
    final initial = name == null || name!.isEmpty ? '?' : name!.characters.first.toUpperCase();
    final reliability = stats?.reliabilityPct;

    return DsCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 60,
                height: 60,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [DsColors.terracotta, DsColors.magenta],
                  ),
                ),
                child: Text(initial, style: DsText.title2.copyWith(color: Colors.white, height: 1)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      onTap: onEditName,
                      borderRadius: BorderRadius.circular(8),
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              display,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: DsText.title3.copyWith(color: name == null ? DsColors.terracotta : DsColors.ink),
                            ),
                          ),
                          const SizedBox(width: 6),
                          if (verified)
                            const Icon(LucideIcons.badgeCheck, size: 18, color: DsColors.emerald)
                          else
                            const Icon(LucideIcons.pencil, size: 14, color: DsColors.faint),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text('🇮🇳 $place', maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.caption),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (energy != null) _Pill('★ $energy', bg: DsColors.terracottaSoft, fg: DsColors.terracotta),
                        if (reliability != null)
                          _Pill('$reliability% reliable', bg: DsColors.emeraldSoft, fg: DsColors.emeraldDeep)
                        else if (stats != null)
                          _Pill(
                            stats!.reliabilityNeeds == 1
                                ? 'Reliability after 1 more plan'
                                : 'Reliability after ${stats!.reliabilityNeeds} plans',
                            bg: DsColors.cream,
                            fg: DsColors.muted,
                          ),
                        if (!verified)
                          GestureDetector(
                            onTap: onVerify,
                            child: const _Pill('Get verified ›', bg: DsColors.violetSoft, fg: DsColors.violet),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: DsColors.border),
          const SizedBox(height: 12),
          InkWell(
            onTap: onEditOneLiner,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('YOUR VIBE ONE-LINER', style: DsText.eyebrow.copyWith(fontSize: 10, color: DsColors.muted)),
                        const SizedBox(height: 4),
                        Text(
                          oneLiner == null ? 'Add a line your group sees before the plan' : '“$oneLiner”',
                          style: oneLiner == null ? DsText.caption.c(DsColors.terracotta) : DsText.body.copyWith(color: DsColors.ink),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 34,
                    height: 34,
                    decoration: const BoxDecoration(color: DsColors.cream, shape: BoxShape.circle),
                    child: const Icon(LucideIcons.pencil, size: 15, color: DsColors.ink2),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, {required this.bg, required this.fg});
  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
    child: Text(
      text,
      style: DsText.micro.copyWith(color: fg, fontWeight: FontWeight.w800),
    ),
  );
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.icon, required this.tone, required this.value, required this.label});
  final IconData icon;
  final Color tone;
  final int? value;
  final String label;

  @override
  Widget build(BuildContext context) => DsCard(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: tone),
        const SizedBox(height: 10),
        if (value == null)
          const DsSkeleton(width: 36, height: 26, radius: 8)
        else
          Text('$value', style: DsText.figure.copyWith(color: tone)),
        const SizedBox(height: 4),
        Text(label, style: DsText.caption),
      ],
    ),
  );
}

class _HostCard extends StatelessWidget {
  const _HostCard();

  @override
  Widget build(BuildContext context) => NytoPressable(
    onTap: () => HostPlanScreen.open(context),
    scale: 0.98,
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: DsColors.violetSoft,
        borderRadius: BorderRadius.circular(DsRadius.lg),
        border: Border.all(color: const Color(0x336366F1)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(LucideIcons.sparkles, size: 20, color: DsColors.violet),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Host your own plan', style: DsText.label.c(DsColors.violet)),
                const SizedBox(height: 4),
                Text(
                  'Post a dinner, a match or a movie for up to 8 people. Clubs and venues can host up to 150.',
                  style: DsText.caption.c(DsColors.ink2),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const Icon(LucideIcons.chevronRight, size: 18, color: DsColors.violet),
        ],
      ),
    ),
  );
}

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
              for (var i = 0; i < rows.length; i++) ...[if (i > 0) const Divider(height: 1, indent: 60, color: DsColors.border), rows[i]],
            ],
          ),
        ),
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.onTap, this.subtitle, this.value, this.accent});
  final IconData icon;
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
            decoration: BoxDecoration(color: DsColors.cream, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 17, color: accent ?? DsColors.ink2),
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
          const Icon(LucideIcons.chevronRight, size: 18, color: DsColors.faint),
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
