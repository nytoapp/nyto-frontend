import 'package:flutter/material.dart';
import 'package:nyto_app/app/session.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/auth/providers/facebook_auth.dart';
import 'package:nyto_app/core/auth/providers/google_auth.dart';
import 'package:nyto_app/core/kyc/kyc_session.dart';
import 'package:nyto_app/core/prefs/city_prefs.dart';
import 'package:nyto_app/core/profile/profile_name.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/auth/welcome_screen.dart';
import 'package:nyto_app/features/profile/my_bookings_screen.dart';
import 'package:nyto_app/features/settings/area_settings_screen.dart';
import 'package:nyto_app/features/settings/help_center_screen.dart';
import 'package:nyto_app/features/settings/help_topic_screen.dart';
import 'package:nyto_app/features/settings/language_settings_screen.dart';
import 'package:nyto_app/features/settings/login_security_screen.dart';
import 'package:nyto_app/features/settings/notification_preferences_screen.dart';
import 'package:nyto_app/features/settings/open_ticket_sheet.dart';
import 'package:nyto_app/features/settings/rate_app_sheet.dart';
import 'package:nyto_app/features/settings/settings_chrome.dart';
import 'package:nyto_app/features/verification/verify_identity_hub_screen.dart';
import 'package:share_plus/share_plus.dart';

/// Keep in step with `version:` in pubspec.yaml.
const String _appVersion = '1.0.0';

const String _inviteText =
    'Come to a NYTO table with me: six seats, good company and a proper '
    'dinner in Hyderabad, all arranged. Get the NYTO app to book a seat.';

const String _offlineMessage =
    'We couldn’t reach NYTO. Check your connection and try again.';

enum _Load { loading, ready, failed }

/// Profile tab — identity, stats, streak and every settings entry point.
///
/// Lives inside Home's IndexedStack: solid ground background, scroll content
/// ends with nav clearance, and the name field never takes focus on its own.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.onCityChanged});

  /// Called with the selected area id when location changes.
  final ValueChanged<String>? onCityChanged;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const _streakGoal = 3;

  String _area = LocationPrefs.allAreas;
  String _language = 'English';

  // Identity
  String _displayName = '';
  bool _nameMissing = true;
  bool _editingName = false;
  bool _savingName = false;
  String? _nameError;
  late final TextEditingController _nameController;
  final FocusNode _nameFocus = FocusNode();

  String? _socialEnergy;
  String? _oneLiner;
  String? _authProvider;

  // Verification (server first, local cache as fallback)
  String? _serverVerification;
  bool _verified = false;
  String _verifyStatus = 'Not verified';

  // Stats
  _Load _me = _Load.loading;
  String? _meError;
  int _attended = 0;
  int _streak = 0;

  bool _loggingOut = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _loadLocation();
    _loadMe();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  // ── Data ───────────────────────────────────────────────────────────────

  void _applyName(String? raw) {
    final name = ProfileName.real(raw);
    if (name == null) {
      _nameMissing = true;
      _displayName = '';
      return;
    }
    _nameMissing = false;
    _displayName = name;
    if (!_editingName) _nameController.text = name;
  }

  Future<void> _loadLocation() async {
    final area = await LocationPrefs.loadArea();
    if (!mounted) return;
    setState(() => _area = area);
  }

  int _readCount(Object? raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return 0;
  }

  String? _readText(Object? raw) {
    if (raw is! String) return null;
    final v = raw.trim();
    return v.isEmpty ? null : v;
  }

  Future<void> _loadMe() async {
    final local = await ProfileName.loadLocal();
    if (mounted && local != null && _nameMissing) {
      setState(() => _applyName(local));
    }
    try {
      final json = await authApi.me();
      final user = json['user'];
      if (!mounted) return;
      if (user is! Map) {
        setState(() {
          _me = _Load.failed;
          _meError = 'NYTO sent back an empty profile. Try again.';
        });
      } else {
        final first = _readText(user['firstName']);
        final full = _readText(user['fullName']);
        final stored =
            ProfileName.real(first) ?? ProfileName.real(full) ?? local;
        setState(() {
          _applyName(stored);
          _attended = _readCount(user['attendanceCount']);
          _streak = _readCount(user['currentStreak']);
          _socialEnergy = _readText(user['socialEnergy']);
          _oneLiner = _readText(user['tableOneLiner']);
          _authProvider = _readText(user['authProvider']);
          _serverVerification =
              _readText(user['verificationStatus'])?.toUpperCase();
          _me = _Load.ready;
          _meError = null;
        });
        if (ProfileName.real(first) == null && stored != null) {
          try {
            await ProfileName.save(stored);
          } catch (_) {
            // Shown from the local copy; the next save retries the account.
          }
        }
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _me = _Load.failed;
        _meError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _me = _Load.failed;
        _meError = _offlineMessage;
      });
    }
    await _loadVerifyStatus();
  }

  Future<void> _loadVerifyStatus() async {
    final server = _serverVerification;
    if (server == 'APPROVED') {
      await KycSession.markServerApproved();
    }
    final localLabel = await KycSession.statusLabel();
    final localVerified = await KycSession.isVerified();
    if (!mounted) return;
    setState(() {
      switch (server) {
        case 'APPROVED':
          _verified = true;
          _verifyStatus = 'Verified';
        case 'SUBMITTED':
          _verified = false;
          _verifyStatus = 'In review — we’ll update you here';
        case 'REJECTED':
          _verified = false;
          _verifyStatus = 'Not approved — try again';
        case null:
          // Server unreachable: the local cache is the best we have.
          _verified = localVerified;
          _verifyStatus = localLabel;
        default:
          // Server says pending: a local "verified" flag is stale.
          _verified = false;
          _verifyStatus = localVerified ? 'Not verified' : localLabel;
      }
    });
  }

  // ── Actions ────────────────────────────────────────────────────────────

  void _startEditingName() {
    setState(() {
      _editingName = true;
      _nameError = null;
      _nameController.text = _displayName;
    });
    // User asked to edit, so focus follows the tap — never on first paint.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _nameFocus.requestFocus();
    });
  }

  void _cancelEditingName() {
    _nameFocus.unfocus();
    setState(() {
      _editingName = false;
      _nameError = null;
      _nameController.text = _displayName;
    });
  }

  Future<void> _saveTypedName() async {
    if (_savingName) return;
    final next = _nameController.text.trim();
    if (next.length < 2) {
      setState(() => _nameError = 'Use at least 2 letters.');
      return;
    }
    setState(() {
      _savingName = true;
      _nameError = null;
    });
    try {
      final saved = await ProfileName.save(next);
      if (!mounted) return;
      _nameFocus.unfocus();
      setState(() {
        _editingName = false;
        _applyName(saved);
      });
      showNytoToast(context, 'Name saved');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _nameError = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _nameError = 'Couldn’t save your name. Try again.');
    } finally {
      if (mounted) setState(() => _savingName = false);
    }
  }

  Future<void> _editOneLiner() async {
    final saved = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _OneLinerSheet(initial: _oneLiner),
    );
    if (saved == null || !mounted) return;
    setState(() => _oneLiner = saved);
    showNytoToast(context, 'One-liner saved');
  }

  Future<void> _openVerify() async {
    await openSettingsPage<void>(context, const VerifyIdentityHubScreen());
    if (!mounted) return;
    await _loadMe();
  }

  Future<void> _openLocation() async {
    final next = await openSettingsPage<String>(
      context,
      AreaSettingsScreen(selectedArea: _area),
    );
    if (next == null || !mounted) return;
    await LocationPrefs.saveArea(next);
    if (!mounted) return;
    setState(() => _area = next);
    widget.onCityChanged?.call(next);
  }

  Future<void> _openLanguage() async {
    final next = await openSettingsPage<String>(
      context,
      LanguageSettingsScreen(selected: _language),
    );
    if (next != null && mounted) setState(() => _language = next);
  }

  Future<void> _invite() async {
    try {
      await SharePlus.instance.share(
        ShareParams(text: _inviteText, subject: 'Come to a NYTO table'),
      );
    } catch (_) {
      if (!mounted) return;
      showNytoToast(context, 'Couldn’t open sharing. Try again.', error: true);
    }
  }

  Future<void> _confirmLogOut() async {
    if (_loggingOut) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => const _ConfirmLogOutDialog(),
    );
    if (ok == true) await _logOut();
  }

  Future<void> _logOut() async {
    if (_loggingOut) return;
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
      showNytoToast(context, 'Couldn’t log out. Try again.', error: true);
      return;
    }
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const WelcomeScreen()),
      (_) => false,
    );
  }

  // ── Labels ─────────────────────────────────────────────────────────────

  String get _initials {
    final parts = _displayName
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '';
    final first = parts.first.characters.first.toUpperCase();
    if (parts.length == 1) return first;
    return first + parts.last.characters.first.toUpperCase();
  }

  String? get _energyLabel => switch (_socialEnergy) {
        'introverted' => 'Introvert',
        'ambiverted' => 'Ambivert',
        'extroverted' => 'Extrovert',
        _ => null,
      };

  String get _signInLabel => switch (_authProvider?.toUpperCase()) {
        'GOOGLE' => 'Signed in with Google',
        'APPLE' => 'Signed in with Apple',
        'FACEBOOK' => 'Signed in with Facebook',
        'EMAIL' => 'Signed in with an email code',
        'PHONE' => 'Signed in with a phone code',
        _ => 'How you sign in, delete account',
      };

  String get _streakCopy {
    final s = _streak;
    if (s <= 0) {
      return 'Show up three nights in a row to fill the bar. A no-show resets it.';
    }
    if (s == 1) return 'One night down. Two more in a row fills the bar.';
    if (s == 2) return 'One more night in a row fills the bar.';
    return '$s nights in a row. Keep showing up.';
  }

  // ── Build ──────────────────────────────────────────────────────────────

  Widget _reveal(int index, Widget child) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return NytoReveal(index: index, child: child);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NytoColors.ground,
      body: ColoredBox(
        color: NytoColors.ground,
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            color: NytoColors.cta,
            backgroundColor: NytoColors.surfaceElevated,
            onRefresh: _loadMe,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              keyboardDismissBehavior:
                  ScrollViewKeyboardDismissBehavior.onDrag,
              // 120 bottom = floating nav clearance (kNytoNavClearance + 8).
              padding: const EdgeInsets.fromLTRB(
                NytoSpace.gutter,
                NytoSpace.md,
                NytoSpace.gutter,
                120,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text('Profile', style: NytoText.title1),
                  ),
                  const SizedBox(height: NytoSpace.xl),
                  _reveal(0, _buildHero()),
                  const SizedBox(height: NytoSpace.sm),
                  if (_me == _Load.failed) ...[
                    NytoErrorBanner(
                      title: 'Couldn’t load your profile',
                      message: _meError ?? _offlineMessage,
                      onRetry: _loadMe,
                    ),
                    const SizedBox(height: NytoSpace.sm),
                  ],
                  _reveal(1, _buildStats()),
                  const SizedBox(height: NytoSpace.sm),
                  _reveal(2, _buildStreak()),
                  const SizedBox(height: NytoSpace.section),
                  _reveal(4, _buildAccount()),
                  const SizedBox(height: NytoSpace.xl),
                  _reveal(5, _buildPreferences()),
                  const SizedBox(height: NytoSpace.xl),
                  _reveal(6, _buildHelp()),
                  const SizedBox(height: NytoSpace.section),
                  _reveal(
                    7,
                    NytoButton.destructive(
                      label: _loggingOut ? 'Logging out' : 'Log out',
                      icon: Icons.logout_rounded,
                      loading: _loggingOut,
                      onPressed: _confirmLogOut,
                    ),
                  ),
                  const SizedBox(height: NytoSpace.xxl),
                  _buildFooter(),
                  const SizedBox(height: NytoSpace.xxl),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHero() {
    final showNameField = _editingName || (_nameMissing && _me != _Load.loading);
    final nameLoading = _nameMissing && _me == _Load.loading;
    final energy = _energyLabel;

    return NytoCard(
      radius: NytoRadius.hero,
      padding: const EdgeInsets.all(NytoSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _Avatar(initials: _initials, size: 72),
              const SizedBox(width: NytoSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (nameLoading)
                      const NytoSkeleton(width: 140, height: 26)
                    else if (showNameField)
                      _buildNameField()
                    else
                      _NameLine(name: _displayName, verified: _verified),
                    const SizedBox(height: 6),
                    _LocationLine(
                      label: (_area.isEmpty || _area == LocationPrefs.allAreas)
                          ? LocationPrefs.launchCity
                          : _area,
                    ),
                    if (energy != null && !showNameField) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          NytoTag(
                            energy,
                            tone: NytoTagTone.accent,
                            icon: Icons.graphic_eq_rounded,
                            dense: true,
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (!showNameField && !nameLoading)
                Padding(
                  padding: const EdgeInsets.only(left: NytoSpace.xxs),
                  child: NytoIconButton(
                    icon: Icons.edit_outlined,
                    size: 38,
                    tooltip: 'Edit name',
                    onPressed: _startEditingName,
                  ),
                ),
            ],
          ),
          if (showNameField) ...[
            const SizedBox(height: NytoSpace.sm),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'First name only. It’s how your table will know you.',
                    style: NytoText.caption.on(NytoColors.subtext),
                  ),
                ),
                if (_editingName && !_nameMissing) ...[
                  const SizedBox(width: NytoSpace.xs),
                  NytoButton.text(
                    label: 'Cancel',
                    size: NytoButtonSize.small,
                    onPressed: _savingName ? null : _cancelEditingName,
                  ),
                ],
                const SizedBox(width: NytoSpace.xs),
                NytoButton(
                  label: 'Save',
                  size: NytoButtonSize.small,
                  expand: false,
                  loading: _savingName,
                  onPressed: _saveTypedName,
                ),
              ],
            ),
          ],
          const SizedBox(height: NytoSpace.md),
          const NytoDivider(),
          const SizedBox(height: NytoSpace.xxs),
          _OneLinerRow(
            text: _oneLiner,
            loading: _me == _Load.loading && _oneLiner == null,
            onTap: _editOneLiner,
          ),
        ],
      ),
    );
  }

  Widget _buildNameField() {
    return TextField(
      controller: _nameController,
      focusNode: _nameFocus,
      autofocus: false,
      enabled: !_savingName,
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.done,
      maxLength: 40,
      onChanged: (_) {
        if (_nameError != null) setState(() => _nameError = null);
      },
      onSubmitted: (_) => _saveTypedName(),
      style: NytoText.headline,
      decoration: InputDecoration(
        isDense: true,
        counterText: '',
        hintText: 'Your first name',
        errorText: _nameError,
        errorMaxLines: 2,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
      ),
    );
  }

  Widget _buildStats() {
    final loading = _me == _Load.loading;
    final failed = _me == _Load.failed;
    // IntrinsicHeight bounds the stretch; without it the Row gets infinite
    // height inside the scroll view and the whole Profile tab paints blank.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _StatTile(
              icon: Icons.restaurant_rounded,
              value: failed ? null : '$_attended',
              loading: loading,
              label: _attended == 1 ? 'Night attended' : 'Nights attended',
            ),
          ),
          const SizedBox(width: NytoSpace.sm),
          Expanded(
            child: _StatTile(
              icon: Icons.local_fire_department_rounded,
              flame: true,
              value: failed ? null : '$_streak',
              loading: loading,
              label: 'Night streak',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStreak() {
    final filled = _me == _Load.ready ? _streak.clamp(0, _streakGoal) : 0;
    return NytoCard(
      flat: true,
      padding: const EdgeInsets.fromLTRB(
        NytoSpace.lg,
        NytoSpace.md,
        NytoSpace.lg,
        NytoSpace.lg,
      ),
      child: Semantics(
        label: 'Keep it going. $filled of $_streakGoal nights in a row.',
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('Keep it going', style: NytoText.headline)),
                Text(
                  '$filled of $_streakGoal',
                  style: NytoText.label.on(NytoColors.cta),
                ),
              ],
            ),
            const SizedBox(height: NytoSpace.xxs),
            Text(_streakCopy, style: NytoText.footnote.copyWith(
              fontWeight: FontWeight.w400,
            )),
            const SizedBox(height: NytoSpace.md),
            Row(
              children: [
                for (var i = 0; i < _streakGoal; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: AnimatedContainer(
                      duration: settingsMotion(
                        context,
                        Duration(milliseconds: 220 + i * 40),
                      ),
                      curve: Curves.easeOutCubic,
                      height: 8,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(NytoRadius.pill),
                        color: i < filled
                            ? NytoColors.cta
                            : NytoColors.surfaceSoft,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBookings() {
    return SettingsGlassGroup(
      children: [
        SettingsNavRow(
          icon: Icons.confirmation_number_outlined,
          label: 'My bookings',
          subtitle: 'Upcoming nights and entry codes',
          onTap: () => openSettingsPage<void>(context, const MyBookingsScreen()),
        ),
      ],
    );
  }

  Widget _buildAccount() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SettingsSectionLabel('Account'),
        SettingsGlassGroup(
          children: [
            SettingsNavRow(
              icon: _verified
                  ? Icons.verified_user_rounded
                  : Icons.verified_user_outlined,
              label: 'Identity verification',
              subtitle: _verifyStatus,
              onTap: _openVerify,
            ),
            SettingsNavRow(
              icon: Icons.lock_outline_rounded,
              label: 'Login & security',
              subtitle: _signInLabel,
              onTap: () =>
                  openSettingsPage<void>(context, const LoginSecurityScreen()),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPreferences() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SettingsSectionLabel('Preferences'),
        SettingsGlassGroup(
          children: [
            SettingsNavRow(
              icon: Icons.place_outlined,
              label: 'Location',
              subtitle: LocationPrefs.profileSubtitle(_area),
              onTap: _openLocation,
            ),
            SettingsNavRow(
              icon: Icons.translate_rounded,
              label: 'App language',
              value: _language,
              onTap: _openLanguage,
            ),
            SettingsNavRow(
              icon: Icons.notifications_none_rounded,
              label: 'Notifications',
              subtitle: 'Choices saved on this device',
              onTap: () => openSettingsPage<void>(
                context,
                const NotificationPreferencesScreen(),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildHelp() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SettingsSectionLabel('Help & feedback'),
        SettingsGlassGroup(
          children: [
            SettingsNavRow(
              icon: Icons.help_outline_rounded,
              label: 'Help Center',
              subtitle: 'Answers to common questions',
              onTap: () =>
                  openSettingsPage<void>(context, const HelpCenterScreen()),
            ),
            SettingsNavRow(
              icon: Icons.menu_book_outlined,
              label: 'How NYTO works',
              subtitle: 'Booking, the reveal and the night itself',
              onTap: () => openSettingsPage<void>(
                context,
                HelpTopicScreen(
                  title: HelpTopics.gettingStarted,
                  articles: HelpTopics.articlesFor(HelpTopics.gettingStarted),
                ),
              ),
            ),
            SettingsNavRow(
              icon: Icons.chat_bubble_outline_rounded,
              label: 'Contact NYTO',
              subtitle: 'Send the team a message',
              onTap: () => showOpenTicketSheet(context),
            ),
            SettingsNavRow(
              icon: Icons.person_add_alt_rounded,
              label: 'Invite friends',
              subtitle: 'Share NYTO with someone',
              onTap: _invite,
            ),
            SettingsNavRow(
              icon: Icons.favorite_border_rounded,
              label: 'Rate the app',
              onTap: () => showRateAppSheet(context),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFooter() {
    return Semantics(
      label: 'NYTO version $_appVersion',
      excludeSemantics: true,
      child: Column(
        children: [
          const Image(
            image: AssetImage('assets/brand/nyto_icon_ring_only.png'),
            width: 36,
            height: 36,
            filterQuality: FilterQuality.high,
          ),
          const SizedBox(height: NytoSpace.xs),
          Text(
            'Version $_appVersion',
            style: NytoText.caption.on(NytoColors.subtext),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Pieces
// ═══════════════════════════════════════════════════════════════════════════

class _Avatar extends StatelessWidget {
  const _Avatar({required this.initials, required this.size});

  final String initials;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [NytoColors.ctaSoft, NytoColors.ctaDeep],
          ),
          border: Border.all(color: NytoColors.surfaceElevated, width: 3),
          boxShadow: [
            BoxShadow(
              color: NytoColors.ctaDeep.withValues(alpha: 0.22),
              blurRadius: 16,
              spreadRadius: -4,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: initials.isEmpty
            ? Icon(
                Icons.person_outline_rounded,
                color: NytoColors.onPrimaryCta,
                size: size * 0.42,
              )
            : Text(
                initials,
                style: NytoText.title2.copyWith(
                  fontSize: size * (initials.length > 1 ? 0.36 : 0.42),
                  color: NytoColors.onPrimaryCta,
                ),
              ),
      ),
    );
  }
}

class _NameLine extends StatelessWidget {
  const _NameLine({required this.name, required this.verified});

  final String name;
  final bool verified;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: verified ? '$name, verified' : name,
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(
          text: name,
          children: [
            if (verified)
              const WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Icon(
                    Icons.verified_rounded,
                    size: 20,
                    color: NytoColors.cta,
                  ),
                ),
              ),
          ],
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: NytoText.title2,
      ),
    );
  }
}

class _LocationLine extends StatelessWidget {
  const _LocationLine({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.place_outlined, size: 15, color: NytoColors.subtext),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: NytoText.footnote,
          ),
        ),
      ],
    );
  }
}

class _OneLinerRow extends StatelessWidget {
  const _OneLinerRow({
    required this.text,
    required this.loading,
    required this.onTap,
  });

  final String? text;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: NytoSkeleton(height: 14, width: 200),
      );
    }
    final has = text != null;
    return Semantics(
      button: true,
      label: has
          ? 'Your table one-liner: $text. Edit'
          : 'Add a one-liner for your table',
      excludeSemantics: true,
      child: NytoPressable(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Icon(
                  has ? Icons.format_quote_rounded : Icons.add_rounded,
                  size: 20,
                  color: NytoColors.cta,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        has ? text! : 'Add a one-liner',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: has
                            ? NytoText.body
                            : NytoText.bodyStrong.on(NytoColors.cta),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Your tablemates see this after the night.',
                        style: NytoText.caption,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: NytoSpace.xs),
                Icon(
                  has ? Icons.edit_outlined : Icons.chevron_right_rounded,
                  size: 18,
                  color: NytoColors.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.value,
    required this.label,
    required this.loading,
    this.flame = false,
  });

  final IconData icon;

  /// Null when the number couldn't be loaded — shown as a dash, never a 0.
  final String? value;
  final String label;
  final bool loading;

  /// The streak flame is the one orange in the app.
  final bool flame;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: loading
          ? '$label, loading'
          : '$label: ${value ?? 'unavailable'}',
      excludeSemantics: true,
      child: NytoCard(
        flat: true,
        padding: const EdgeInsets.all(NytoSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NytoIconTile(
              icon: icon,
              size: 36,
              accent: !flame,
              color: flame ? NytoColors.orange : null,
            ),
            const SizedBox(height: NytoSpace.md),
            if (loading)
              const NytoSkeleton(width: 40, height: 30, radius: 8)
            else
              Text(
                value ?? '—',
                style: NytoText.figure.copyWith(fontSize: 32),
              ),
            const SizedBox(height: 6),
            Text(label, style: NytoText.footnote),
          ],
        ),
      ),
    );
  }
}

class _ConfirmLogOutDialog extends StatelessWidget {
  const _ConfirmLogOutDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
      actionsPadding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      title: Text('Log out of NYTO?', style: NytoText.title3),
      content: Text(
        'Your bookings stay put. Sign back in any time.',
        style: NytoText.callout,
      ),
      actions: [
        Row(
          children: [
            Expanded(
              child: NytoButton.secondary(
                label: 'Cancel',
                size: NytoButtonSize.medium,
                onPressed: () => Navigator.pop(context, false),
              ),
            ),
            const SizedBox(width: NytoSpace.sm),
            Expanded(
              child: NytoButton.destructive(
                label: 'Log out',
                size: NytoButtonSize.medium,
                onPressed: () => Navigator.pop(context, true),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Edits `tableOneLiner` (2–80 chars) on the account. Pops with the saved
/// text, or null when dismissed.
class _OneLinerSheet extends StatefulWidget {
  const _OneLinerSheet({this.initial});

  final String? initial;

  @override
  State<_OneLinerSheet> createState() => _OneLinerSheetState();
}

class _OneLinerSheetState extends State<_OneLinerSheet> {
  late final TextEditingController _c =
      TextEditingController(text: widget.initial ?? '');
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = _c.text.trim();
    if (text.length < 2) {
      setState(() => _error = 'Write at least 2 characters.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final json = await authApi.updateMe({'tableOneLiner': text});
      final user = json['user'];
      final saved = user is Map && user['tableOneLiner'] is String
          ? (user['tableOneLiner'] as String).trim()
          : text;
      if (!mounted) return;
      Navigator.pop(context, saved);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _offlineMessage;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        NytoSpace.xl,
        0,
        NytoSpace.xl,
        NytoSpace.xl + inset,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Your table one-liner', style: NytoText.title2),
            const SizedBox(height: NytoSpace.xs),
            Text(
              'One line your tablemates see after the night. Keep it light.',
              style: NytoText.callout,
            ),
            const SizedBox(height: NytoSpace.lg),
            TextField(
              controller: _c,
              autofocus: true,
              enabled: !_saving,
              maxLength: 80,
              minLines: 2,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              style: NytoText.body,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: const InputDecoration(
                hintText: 'New in the city, into long dinners',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: NytoSpace.sm),
              NytoErrorBanner(message: _error!),
            ],
            const SizedBox(height: NytoSpace.lg),
            NytoButton(label: 'Save', loading: _saving, onPressed: _save),
          ],
        ),
      ),
    );
  }
}
