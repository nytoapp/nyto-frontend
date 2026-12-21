import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/auth/auth_user.dart';
import 'package:nyto_app/core/prefs/city_prefs.dart';
import 'package:nyto_app/core/profile/profile_name.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/explore/data/explore_repository.dart';
import 'package:nyto_app/features/home/home_screen.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

// ─────────────────────────────────────────────────────────────────────────────
// What the card asks, as plain data (unit-tested)
// ─────────────────────────────────────────────────────────────────────────────

/// When someone is usually free. Ids match the server's FREE_TIMES.
enum FreeTime {
  morning('Mornings', 'Before noon', LucideIcons.sunrise),
  afternoon('Afternoons', '12 – 5 pm', LucideIcons.sun),
  evening('Evenings', 'After 5 pm', LucideIcons.sunset),
  weekend('Weekends', 'Sat & Sun', LucideIcons.calendarHeart);

  const FreeTime(this.label, this.hint, this.icon);

  final String label;
  final String hint;
  final IconData icon;

  /// Whether a plan starting at [start] (local time) fits this slot.
  bool fits(DateTime start) => switch (this) {
    morning => start.hour < 12,
    afternoon => start.hour >= 12 && start.hour < 17,
    evening => start.hour >= 17,
    weekend => start.weekday == DateTime.saturday || start.weekday == DateTime.sunday,
  };

  static FreeTime? parse(String id) {
    for (final t in values) {
      if (t.name == id) return t;
    }
    return null;
  }
}

/// One photo tile: a kind of plan, and the interests it stands for.
class VibeTile {
  const VibeTile(this.category, this.label, this.interests);

  final DsCategory category;
  final String label;

  /// Interest ids saved when the tile is picked (ids from interest_catalog.dart).
  final List<String> interests;

  static const all = <VibeTile>[
    VibeTile(DsCategory.dining, 'Food & chai', ['food', 'tea_coffee', 'brunch']),
    VibeTile(DsCategory.sports, 'Sport & fitness', ['badminton', 'running', 'football']),
    VibeTile(DsCategory.music, 'Live music', ['music', 'concerts']),
    VibeTile(DsCategory.movies, 'Films & comedy', ['film', 'standup']),
    VibeTile(DsCategory.games, 'Game time', ['board_games', 'quizzes']),
    VibeTile(DsCategory.work, 'Founders', ['startups', 'tech']),
  ];

  /// Tiles a member's saved interests already point to.
  static Set<DsCategory> fromInterests(Iterable<String> ids) {
    final picked = ids.toSet();
    return {
      for (final t in all)
        if (t.interests.any(picked.contains)) t.category,
    };
  }
}

/// The answers on the card, and what they add up to.
@immutable
class DayAnswers {
  const DayAnswers({this.vibes = const {}, this.times = const {}, this.name = '', this.birthday});

  final Set<DsCategory> vibes;
  final Set<FreeTime> times;
  final String name;
  final DateTime? birthday;

  static const minAge = 18;

  static int ageOn(DateTime birthday, DateTime today) {
    var age = today.year - birthday.year;
    if (today.month < birthday.month || (today.month == birthday.month && today.day < birthday.day)) age--;
    return age;
  }

  bool get hasName => name.trim().length >= 2;
  bool oldEnough(DateTime today) => birthday != null && ageOn(birthday!, today) >= minAge;
  bool ready(DateTime today) => hasName && oldEnough(today);

  /// What still stands between them and the app, in plain words.
  String? missing(DateTime today) {
    if (!hasName && birthday == null) return 'Add your name and birthday';
    if (!hasName) return 'Add your first name';
    if (birthday == null) return 'Add your birthday';
    if (!oldEnough(today)) return 'NYTO is for people 18 and over';
    return null;
  }

  /// Interest ids to save: every picked tile's interests, in tile order.
  List<String> get interestIds => [
    for (final t in VibeTile.all)
      if (vibes.contains(t.category)) ...t.interests,
  ];

  /// Plans that fit: a picked vibe (or any, if none picked) at a picked time
  /// (or any time, if none picked). Soonest first.
  List<PlanCard> matches(Iterable<PlanCard> plans) {
    final seen = <String>{};
    return [
      for (final p in plans)
        if (seen.add(p.id) &&
            (vibes.isEmpty || vibes.contains(p.category)) &&
            (times.isEmpty || times.any((t) => t.fits(p.startsAt.toLocal()))))
          p,
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  DayAnswers copyWith({Set<DsCategory>? vibes, Set<FreeTime>? times, String? name, DateTime? birthday}) =>
      DayAnswers(vibes: vibes ?? this.vibes, times: times ?? this.times, name: name ?? this.name, birthday: birthday ?? this.birthday);
}

// ─────────────────────────────────────────────────────────────────────────────
// Screen
// ─────────────────────────────────────────────────────────────────────────────

/// "Your day in Hyderabad": the whole new-member profile on one card.
///
/// Three quick answers (what you're into, when you're free, who you are)
/// while a live bar at the bottom shows the plans those answers open up.
/// Everything else (gender, social energy, notifications) is asked later,
/// when it matters.
class DayCardOnboarding extends StatefulWidget {
  const DayCardOnboarding({super.key, required this.user, this.returnWhenDone = false, this.repository});

  final AuthUser user;

  /// True when opened over a screen the member was using (the join card):
  /// pop back with `true` so their action carries on. Otherwise go Home.
  final bool returnWhenDone;
  final ExploreRepository? repository;

  @override
  State<DayCardOnboarding> createState() => _DayCardOnboardingState();
}

class _DayCardOnboardingState extends State<DayCardOnboarding> {
  late DayAnswers _a = DayAnswers(
    name: ProfileName.real(widget.user.firstName) ?? '',
    birthday: DateTime.tryParse(widget.user.dateOfBirth ?? '')?.toLocal(),
  );
  late final TextEditingController _name = TextEditingController(text: _a.name);
  final _nameFocus = FocusNode();
  List<PlanCard> _plans = const [];
  bool _saving = false;
  bool _triedSubmit = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPlans());
  }

  Future<void> _loadPlans() async {
    try {
      final feed = await (widget.repository ?? exploreRepository).feed(city: LocationPrefs.launchCity);
      final all = [if (feed.featured != null) feed.featured!, ...feed.forYou, ...feed.instant, ...feed.open, ...feed.comingSoon];
      final now = DateTime.now();
      if (mounted) setState(() => _plans = all.where((p) => p.startsAt.isAfter(now)).toList());
    } catch (_) {
      // The card works without plans; the live bar just stays quiet.
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  void _toggleVibe(DsCategory c) {
    HapticFeedback.selectionClick();
    final next = {..._a.vibes};
    next.contains(c) ? next.remove(c) : next.add(c);
    setState(() => _a = _a.copyWith(vibes: next));
  }

  void _toggleTime(FreeTime t) {
    HapticFeedback.selectionClick();
    final next = {..._a.times};
    next.contains(t) ? next.remove(t) : next.add(t);
    setState(() => _a = _a.copyWith(times: next));
  }

  Future<void> _pickBirthday() async {
    _nameFocus.unfocus();
    final now = DateTime.now();
    final latest = DateTime(now.year - DayAnswers.minAge, now.month, now.day);
    final earliest = DateTime(now.year - 90, now.month, now.day);
    var initial = _a.birthday ?? DateTime(now.year - 25, 1, 1);
    if (initial.isAfter(latest)) initial = latest;
    if (initial.isBefore(earliest)) initial = earliest;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: earliest,
      lastDate: latest,
      initialDatePickerMode: DatePickerMode.year,
      helpText: 'Your birthday',
      confirmText: 'Done',
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(
            context,
          ).colorScheme.copyWith(primary: DsColors.ink, onPrimary: Colors.white, surface: DsColors.card, onSurface: DsColors.ink),
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(foregroundColor: DsColors.terracotta, textStyle: DsText.button),
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) setState(() => _a = _a.copyWith(birthday: picked));
  }

  Future<void> _submit() async {
    final today = DateTime.now();
    if (!_a.ready(today)) {
      HapticFeedback.lightImpact();
      setState(() => _triedSubmit = true);
      if (!_a.hasName) _nameFocus.requestFocus();
      return;
    }
    setState(() => _saving = true);
    try {
      await ProfileName.save(_a.name);
      final b = _a.birthday!;
      await authApi.updateMe({
        'dateOfBirth': '${b.year.toString().padLeft(4, '0')}-${b.month.toString().padLeft(2, '0')}-${b.day.toString().padLeft(2, '0')}',
        if (_a.vibes.isNotEmpty) 'interests': _a.interestIds,
        if (_a.times.isNotEmpty)
          'freeTimes': [
            for (final t in FreeTime.values)
              if (_a.times.contains(t)) t.name,
          ],
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      final message = e is ApiException && e.message.isNotEmpty ? e.message : 'Couldn’t save that. Check your connection and try again.';
      showDsToast(context, message, icon: LucideIcons.circleAlert);
      return;
    }
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    if (widget.returnWhenDone) {
      Navigator.of(context).pop(true);
    } else {
      await Navigator.of(context).pushAndRemoveUntil(onboardingRoute(const HomeScreen()), (_) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final matches = _a.matches(_plans);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return PopScope(
      // Name and birthday are needed before the app opens; there is nowhere to go back to.
      canPop: false,
      child: AnnotatedRegion(
        value: DsSystemUi.onLight,
        child: Scaffold(
          backgroundColor: DsColors.canvas,
          body: Stack(
            children: [
              GestureDetector(
                onTap: () => _nameFocus.unfocus(),
                child: CustomScrollView(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(22, MediaQuery.paddingOf(context).top + 28, 22, 0),
                      sliver: SliverList.list(
                        children: [
                          Text('WELCOME TO NYTO', style: DsText.eyebrow.c(DsColors.terracotta)),
                          const SizedBox(height: 8),
                          Text('Your day in\nHyderabad', style: DsText.hero),
                          const SizedBox(height: 10),
                          Text('Three quick answers and the city starts fitting you.', style: DsText.callout),
                          const SizedBox(height: 30),
                          _Section(number: 1, title: 'What are you into?', hint: 'Pick any. Change them anytime.'),
                          const SizedBox(height: 14),
                          _VibeGrid(selected: _a.vibes, onToggle: _toggleVibe),
                          const SizedBox(height: 32),
                          _Section(number: 2, title: 'When are you usually free?', hint: 'We’ll lead with plans at those times.'),
                          const SizedBox(height: 14),
                          _TimeGrid(selected: _a.times, onToggle: _toggleTime),
                          const SizedBox(height: 32),
                          _Section(number: 3, title: 'And you are…', hint: 'Only your first name and age show on plans.'),
                          const SizedBox(height: 14),
                          _NameField(
                            controller: _name,
                            focus: _nameFocus,
                            error: _triedSubmit && !_a.hasName,
                            onChanged: (v) => setState(() => _a = _a.copyWith(name: v)),
                          ),
                          const SizedBox(height: 12),
                          _BirthdayTile(
                            birthday: _a.birthday,
                            today: today,
                            error: _triedSubmit && !_a.oldEnough(today),
                            onTap: _pickBirthday,
                          ),
                          SizedBox(height: 150 + bottom),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // Soft veil under the status bar so scrolled tiles never sit behind the clock.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: MediaQuery.paddingOf(context).top + 14,
                child: const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [DsColors.canvas, Color(0x00FAF7F2)],
                        stops: [0.7, 1],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _LiveBar(
                  matches: matches,
                  anyPlans: _plans.isNotEmpty,
                  missing: _a.missing(today),
                  saving: _saving,
                  onGo: _saving ? null : _submit,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.number, required this.title, required this.hint});

  final int number;
  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 26,
          height: 26,
          margin: const EdgeInsets.only(top: 2),
          alignment: Alignment.center,
          decoration: const BoxDecoration(gradient: DsGradients.brand, shape: BoxShape.circle),
          child: Text(
            '$number',
            style: DsText.micro.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: DsText.title2),
              const SizedBox(height: 2),
              Text(hint, style: DsText.caption),
            ],
          ),
        ),
      ],
    );
  }
}

class _VibeGrid extends StatelessWidget {
  const _VibeGrid({required this.selected, required this.onToggle});

  final Set<DsCategory> selected;
  final ValueChanged<DsCategory> onToggle;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.2,
      children: [for (final t in VibeTile.all) _VibeCard(tile: t, on: selected.contains(t.category), onTap: () => onToggle(t.category))],
    );
  }
}

class _VibeCard extends StatelessWidget {
  const _VibeCard({required this.tile, required this.on, required this.onTap});

  final VibeTile tile;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = tile.category;
    return Semantics(
      button: true,
      selected: on,
      label: tile.label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedScale(
          scale: on ? 0.96 : 1,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutBack,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: EdgeInsets.all(on ? 3 : 0),
            decoration: BoxDecoration(
              gradient: on ? DsGradients.brand : null,
              borderRadius: BorderRadius.circular(DsRadius.lg + 3),
              boxShadow: on
                  ? [BoxShadow(color: DsColors.terracotta.withValues(alpha: 0.3), blurRadius: 18, offset: const Offset(0, 8))]
                  : null,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(DsRadius.lg),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DsPhoto(c.fallbackPhoto, category: c),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x00000000), Color(0xB3000000)],
                        stops: [0.35, 1],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 11,
                    child: Row(
                      children: [
                        Icon(c.icon, size: 15, color: Colors.white),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            tile.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DsText.label.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    top: 10,
                    right: 10,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
                      child: on
                          ? Container(
                              key: const ValueKey('on'),
                              width: 26,
                              height: 26,
                              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                              child: const Icon(LucideIcons.check, size: 16, color: DsColors.terracotta),
                            )
                          : Container(
                              key: const ValueKey('off'),
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white.withValues(alpha: 0.85), width: 2),
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TimeGrid extends StatelessWidget {
  const _TimeGrid({required this.selected, required this.onToggle});

  final Set<FreeTime> selected;
  final ValueChanged<FreeTime> onToggle;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 2.5,
      children: [for (final t in FreeTime.values) _TimeChip(time: t, on: selected.contains(t), onTap: () => onToggle(t))],
    );
  }
}

class _TimeChip extends StatelessWidget {
  const _TimeChip({required this.time, required this.on, required this.onTap});

  final FreeTime time;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: on,
      label: '${time.label}, ${time.hint}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: on ? DsColors.ink : DsColors.card,
            borderRadius: BorderRadius.circular(DsRadius.lg),
            border: Border.all(color: on ? DsColors.ink : DsColors.border),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  gradient: on ? DsGradients.brand : null,
                  color: on ? null : DsColors.cream,
                  shape: BoxShape.circle,
                ),
                child: Icon(time.icon, size: 17, color: on ? Colors.white : DsColors.ink2),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      time.label,
                      style: DsText.label.copyWith(fontWeight: FontWeight.w700, color: on ? Colors.white : DsColors.ink),
                    ),
                    Text(time.hint, style: DsText.micro.c(on ? Colors.white.withValues(alpha: 0.7) : DsColors.muted)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NameField extends StatelessWidget {
  const _NameField({required this.controller, required this.focus, required this.error, required this.onChanged});

  final TextEditingController controller;
  final FocusNode focus;
  final bool error;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focus,
      onChanged: onChanged,
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.done,
      maxLength: 40,
      autofillHints: const [AutofillHints.givenName],
      style: DsText.body.copyWith(fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        counterText: '',
        hintText: 'First name',
        prefixIcon: const Icon(LucideIcons.user, size: 18, color: DsColors.muted),
        filled: true,
        fillColor: DsColors.card,
        errorText: error ? 'At least 2 letters' : null,
        contentPadding: const EdgeInsets.symmetric(vertical: 18),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DsRadius.lg),
          borderSide: const BorderSide(color: DsColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DsRadius.lg),
          borderSide: const BorderSide(color: DsColors.terracotta, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DsRadius.lg),
          borderSide: const BorderSide(color: DsColors.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DsRadius.lg),
          borderSide: const BorderSide(color: DsColors.danger, width: 1.6),
        ),
      ),
    );
  }
}

class _BirthdayTile extends StatelessWidget {
  const _BirthdayTile({required this.birthday, required this.today, required this.error, required this.onTap});

  final DateTime? birthday;
  final DateTime today;
  final bool error;
  final VoidCallback onTap;

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  @override
  Widget build(BuildContext context) {
    final b = birthday;
    return Semantics(
      button: true,
      label: b == null ? 'Add your birthday' : 'Birthday ${b.day} ${_months[b.month - 1]} ${b.year}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
          decoration: BoxDecoration(
            color: DsColors.card,
            borderRadius: BorderRadius.circular(DsRadius.lg),
            border: Border.all(color: error ? DsColors.danger : DsColors.border),
          ),
          child: Row(
            children: [
              const Icon(LucideIcons.cake, size: 18, color: DsColors.muted),
              const SizedBox(width: 12),
              Expanded(
                child: b == null
                    ? Text('Your birthday', style: DsText.body.c(DsColors.faint))
                    : Text('${b.day} ${_months[b.month - 1]} ${b.year}', style: DsText.body.copyWith(fontWeight: FontWeight.w600)),
              ),
              if (b != null)
                DsBadge('${DayAnswers.ageOn(b, today)} yrs')
              else
                const Icon(LucideIcons.chevronRight, size: 18, color: DsColors.faint),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom bar: the plans the answers open up, live, and the way in.
class _LiveBar extends StatelessWidget {
  const _LiveBar({required this.matches, required this.anyPlans, required this.missing, required this.saving, required this.onGo});

  final List<PlanCard> matches;
  final bool anyPlans;
  final String? missing;
  final bool saving;
  final VoidCallback? onGo;

  @override
  Widget build(BuildContext context) {
    final n = matches.length;
    final headline = !anyPlans ? 'Your city, ready' : (n == 0 ? 'Nothing fits yet' : (n == 1 ? '1 plan fits you' : '$n plans fit you'));
    final sub = missing ?? (anyPlans && n == 0 ? 'Try another time or vibe' : 'Ready when you are');
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: EdgeInsets.fromLTRB(18, 14, 18, 14 + MediaQuery.paddingOf(context).bottom),
          decoration: const BoxDecoration(
            color: Color(0xEBFFFFFF),
            border: Border(top: BorderSide(color: DsColors.border)),
          ),
          child: Row(
            children: [
              _Thumbs(plans: matches.take(3).toList()),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 240),
                      transitionBuilder: (child, a) => FadeTransition(
                        opacity: a,
                        child: SlideTransition(
                          position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(a),
                          child: child,
                        ),
                      ),
                      child: Text(headline, key: ValueKey(headline), style: DsText.title3, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    const SizedBox(height: 2),
                    Text(sub, style: DsText.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              DsButton('Let’s go', style: DsButtonStyle.brand, size: DsButtonSize.md, loading: saving, onTap: onGo),
            ],
          ),
        ),
      ),
    );
  }
}

class _Thumbs extends StatelessWidget {
  const _Thumbs({required this.plans});

  final List<PlanCard> plans;

  @override
  Widget build(BuildContext context) {
    if (plans.isEmpty) {
      return Container(
        width: 44,
        height: 44,
        decoration: const BoxDecoration(gradient: DsGradients.brand, shape: BoxShape.circle),
        child: const Icon(LucideIcons.mapPin, size: 20, color: Colors.white),
      );
    }
    return SizedBox(
      width: 44 + (plans.length - 1) * 18,
      height: 44,
      child: Stack(
        children: [
          for (var i = 0; i < plans.length; i++)
            Positioned(
              left: i * 18.0,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                child: Container(
                  key: ValueKey(plans[i].id),
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2.5),
                  ),
                  child: ClipOval(child: DsPhoto(plans[i].photo, category: plans[i].category)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
