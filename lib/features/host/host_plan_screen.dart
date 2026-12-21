import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/explore/data/explore_repository.dart';
import 'package:nyto_app/features/explore/explore_format.dart';
import 'package:nyto_app/features/explore/plan_detail_screen.dart';
import 'package:nyto_app/features/host/data/host_models.dart';
import 'package:nyto_app/features/host/hosted_plan_screen.dart';
import 'package:nyto_app/features/passes/data/passes_models.dart';

/// "Host a plan": three quick questions (what → when & where → who) under a
/// live preview of the plan card, which builds itself as the host answers. Every limit comes from the server's [HostProfile], so the
/// app never offers something the server would refuse.
class HostPlanScreen extends StatefulWidget {
  const HostPlanScreen({super.key, this.repository});

  final HostRepository? repository;

  /// Opens the wizard. Completes with true when a plan was published.
  static Future<bool?> open(BuildContext context) =>
      Navigator.of(context).push<bool>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const HostPlanScreen()));

  @override
  State<HostPlanScreen> createState() => _HostPlanScreenState();
}

enum _Step { what, when, who }

/// Photos bundled in the app that organizers can use as a poster.
const _posterChoices = [
  'asset://explore/dining_supper.jpg',
  'asset://explore/dining_cocktails.jpg',
  'asset://explore/sports_stadium.jpg',
  'asset://explore/sports_badminton.jpg',
  'asset://explore/movies_cinema.jpg',
  'asset://explore/movies_indie.jpg',
  'asset://explore/board_games.jpg',
  'asset://explore/music_live.jpg',
  'asset://explore/work_cafe.jpg',
];

const _hostable = [DsCategory.movies, DsCategory.sports, DsCategory.dining, DsCategory.games, DsCategory.music, DsCategory.work];

class _HostPlanScreenState extends State<HostPlanScreen> {
  late final HostRepository _repo = widget.repository ?? hostRepository;
  late Future<HostProfile> _profile = _repo.profile();

  _Step _step = _Step.what;
  PlanMode? _mode;
  DsCategory? _category;
  final _title = TextEditingController();
  final _about = TextEditingController();
  final _venue = TextEditingController();
  String? _area;
  DateTime? _startsAt;
  int? _spots;
  int _price = 0;
  String? _poster;
  bool _publishing = false;

  @override
  void initState() {
    super.initState();
    for (final c in [_title, _venue]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _about.dispose();
    _venue.dispose();
    super.dispose();
  }

  bool _stepValid(HostProfile p) => switch (_step) {
    _Step.what => _category != null && _title.text.trim().length >= 4,
    _Step.when => _area != null && _venue.text.trim().length >= 2 && _startsAt != null,
    _Step.who => _mode != null && _spots != null && (_mode == PlanMode.findCompany || _price <= p.maxPrice),
  };

  void _goTo(_Step step) {
    if (!mounted) return;
    setState(() => _step = step);
  }

  /// True once the host has entered anything worth keeping.
  bool get _hasDraft =>
      _mode != null ||
      _category != null ||
      _title.text.trim().isNotEmpty ||
      _about.text.trim().isNotEmpty ||
      _venue.text.trim().isNotEmpty ||
      _area != null ||
      _startsAt != null;

  Future<void> _close() async {
    if (_hasDraft) {
      final discard = await showDsSheet<bool>(
        context,
        title: 'Discard this plan?',
        subtitle: 'What you’ve filled in so far won’t be saved.',
        builder: (ctx) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DsButton('Keep editing', expand: true, onTap: () => Navigator.of(ctx).pop(false)),
            const SizedBox(height: 10),
            DsButton('Discard', style: DsButtonStyle.outline, expand: true, onTap: () => Navigator.of(ctx).pop(true)),
          ],
        ),
      );
      if (discard != true || !mounted) return;
    }
    Navigator.of(context).pop();
  }

  void _go(int delta) {
    FocusScope.of(context).unfocus();
    final next = _step.index + delta;
    if (next < 0) {
      _close();
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _step = _Step.values[next.clamp(0, _Step.values.length - 1)]);
  }

  Future<void> _publish(HostProfile p) async {
    // Re-check what can go stale while the host sits on the review step.
    final category = _category?.apiId;
    if (category == null) {
      showDsToast(context, 'Pick a category for your plan.', icon: LucideIcons.circleAlert);
      return _goTo(_Step.what);
    }
    final earliest = DateTime.now().add(Duration(minutes: p.minLeadMinutes));
    if (_startsAt == null || _startsAt!.isBefore(earliest)) {
      showDsToast(
        context,
        'That time is too soon now. Pick a time at least ${p.minLeadMinutes ~/ 60} hours away.',
        icon: LucideIcons.clock,
      );
      return _goTo(_Step.when);
    }
    setState(() => _publishing = true);
    try {
      final id = await _repo.publish(
        HostPlanDraft(
          category: category,
          mode: _mode!,
          title: _title.text,
          description: _about.text,
          area: _area!,
          venueName: _venue.text,
          startsAt: _startsAt!,
          spots: _spots!,
          price: _price,
          coverImageUrl: p.poster ? _poster : null,
        ),
      );
      HapticFeedback.mediumImpact();
      if (!mounted) return;
      await _showPublished(id);
    } catch (e) {
      if (!mounted) return;
      showDsToast(context, e is ApiException ? e.message : 'Couldn’t publish. Check your connection.', icon: LucideIcons.circleAlert);
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  Future<void> _showPublished(String id) async {
    final view = await showDsSheet<bool>(
      context,
      title: 'Your plan is live 🎉',
      subtitle: 'It’s on Explore now. Everyone who joins lands in the plan’s group chat with you.',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DsButton('View my plan', style: DsButtonStyle.brand, expand: true, onTap: () => Navigator.pop(ctx, true)),
          const SizedBox(height: 10),
          DsButton('Done', style: DsButtonStyle.outline, expand: true, onTap: () => Navigator.pop(ctx, false)),
        ],
      ),
    );
    if (!mounted) return;
    final nav = Navigator.of(context);
    nav.pop(true);
    if (view == true) {
      try {
        final detail = await exploreRepository.detail(PlanSource.meetup, id);
        await nav.push(PlanDetailScreen.route(detail.card));
      } catch (_) {
        // The plan is live either way; Explore shows it on refresh.
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Read above the Scaffold: inside it the keyboard inset is already consumed.
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Theme(
      data: DsTheme.of(Theme.of(context)),
      child: PopScope(
        // Every exit goes through _go/_close so a filled-in draft is never lost silently.
        canPop: _publishing,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _go(-1);
        },
        child: Scaffold(
          backgroundColor: DsColors.canvas,
          body: SafeArea(
            bottom: false,
            child: FutureBuilder<HostProfile>(
              future: _profile,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator(color: DsColors.terracotta));
                }
                final p = snap.data;
                if (p == null) {
                  return _Problem(
                    message: 'Couldn’t open hosting. Check your connection.',
                    action: 'Try again',
                    onTap: () => setState(() {
                      _profile = _repo.profile();
                    }),
                  );
                }
                if (p.atLimit) return _AtLimit(max: p.liveCount);
                _spots ??= p.minSpots;
                final last = _step == _Step.values.last;
                return Column(
                  children: [
                    _Header(step: _step, tier: p.tier, clubName: p.clubName, onBack: () => _go(-1)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 4, DsSpace.gutter, 6),
                      child: _LivePreview(
                        compact: typing,
                        category: _category,
                        mode: _mode,
                        title: _title.text.trim(),
                        venue: _venue.text.trim(),
                        area: _area,
                        startsAt: _startsAt,
                        spots: _spots,
                        price: _price,
                        poster: p.poster ? _poster : null,
                      ),
                    ),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 260),
                        switchInCurve: Curves.easeOutCubic,
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: SlideTransition(
                            position: Tween(begin: const Offset(0.04, 0), end: Offset.zero).animate(anim),
                            child: child,
                          ),
                        ),
                        child: KeyedSubtree(key: ValueKey(_step), child: _stepBody(p)),
                      ),
                    ),
                    DsActionBar(
                      action: last && _stepValid(p)
                          ? DsButton(
                              'Publish plan',
                              style: DsButtonStyle.brand,
                              icon: LucideIcons.send,
                              expand: true,
                              loading: _publishing,
                              onTap: _publishing ? null : () => _publish(p),
                            )
                          : DsButton(
                              last ? 'Publish plan' : 'Continue',
                              expand: true,
                              trailingIcon: last ? null : LucideIcons.arrowRight,
                              onTap: _stepValid(p) && !last ? () => _go(1) : null,
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _stepBody(HostProfile p) => switch (_step) {
    _Step.what => _scroll([
      _Title('What are you doing?', 'Pick a kind of plan and give it a name people will want to tap.'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final c in _hostable) DsCategoryPill(category: c, active: _category == c, onTap: () => setState(() => _category = c)),
        ],
      ),
      const SizedBox(height: 20),
      _Field(controller: _title, label: 'Title', hint: 'e.g. Sunday padel doubles', maxLength: 80, minLength: 4),
      const SizedBox(height: 12),
      _Field(
        controller: _about,
        label: 'Details (optional)',
        hint: 'What to expect, what to bring, who it’s for',
        maxLength: 1000,
        lines: 3,
      ),
    ]),
    _Step.when => _scroll([
      _Title('When and where?', 'At least ${p.minLeadMinutes ~/ 60} hours from now, up to ${p.maxLeadDays} days ahead.'),
      _WhenPicker(
        value: _startsAt,
        minLead: Duration(minutes: p.minLeadMinutes),
        maxLead: Duration(days: p.maxLeadDays),
        onChanged: (d) => setState(() => _startsAt = d),
      ),
      const SizedBox(height: 20),
      Text('NEIGHBOURHOOD', style: DsText.eyebrow.c(DsColors.muted)),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final a in p.areas) DsFilterPill(label: a, dropdown: false, active: _area == a, onTap: () => setState(() => _area = a)),
        ],
      ),
      const SizedBox(height: 20),
      _Field(controller: _venue, label: 'Venue', hint: 'e.g. Smash Court Arena', maxLength: 120),
    ]),
    _Step.who => _scroll([
      _Title(
        'Who’s coming?',
        p.tier == HostTier.member ? 'Small groups work best. You’re not counted.' : 'Your guest list, not counting you.',
      ),
      _ChoiceCard(
        icon: LucideIcons.usersRound,
        color: DsColors.violet,
        title: 'Free to join',
        body: 'People match in the group chat first, then book together.',
        selected: _mode == PlanMode.findCompany,
        onTap: () => setState(() => _mode = PlanMode.findCompany),
      ),
      const SizedBox(height: 10),
      _ChoiceCard(
        icon: LucideIcons.ticket,
        color: DsColors.terracotta,
        title: 'Seats already held',
        body: 'You’ve booked the table or tickets. Guests pay their share through NYTO.',
        selected: _mode == PlanMode.seats,
        onTap: () => setState(() => _mode = PlanMode.seats),
      ),
      const SizedBox(height: 22),
      Text('SPOTS', style: DsText.eyebrow.c(DsColors.muted)),
      const SizedBox(height: 10),
      _Stepper(value: _spots!, min: p.minSpots, max: p.maxSpots, onChanged: (v) => setState(() => _spots = v)),
      const SizedBox(height: 8),
      Text('It goes ahead once ${_minGuests(_spots!)} people join.', textAlign: TextAlign.center, style: DsText.caption),
      if (_mode == PlanMode.seats) ...[
        const SizedBox(height: 22),
        Text('PRICE PER SPOT', style: DsText.eyebrow.c(DsColors.muted)),
        const SizedBox(height: 10),
        _PriceField(value: _price, max: p.maxPrice, onChanged: (v) => setState(() => _price = v)),
      ],
      if (p.poster) ...[
        const SizedBox(height: 22),
        Text('POSTER', style: DsText.eyebrow.c(DsColors.muted)),
        const SizedBox(height: 10),
        _PosterPicker(selected: _poster, onChanged: (v) => setState(() => _poster = v)),
      ],
      if (p.tier == HostTier.member) ...[
        const SizedBox(height: 20),
        _Note(LucideIcons.info, 'Members host up to ${p.maxSpots} people. Clubs and venues can host up to 150 once NYTO approves them.'),
      ],
      const SizedBox(height: 12),
      const _Note(
        LucideIcons.shieldCheck,
        'Your plan goes live as soon as you publish. Guests can report anything that breaks NYTO’s guidelines.',
      ),
    ]),
  };

  /// Same rule as the server: half the spots, never below 2.
  static int _minGuests(int spots) => (spots / 2).ceil().clamp(2, spots);

  Widget _scroll(List<Widget> children) => ListView(
    padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 8, DsSpace.gutter, 24),
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    children: children,
  );
}

// ── Pieces ──────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({required this.step, required this.tier, required this.clubName, required this.onBack});

  final _Step step;
  final HostTier tier;
  final String? clubName;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final progress = (step.index + 1) / _Step.values.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, DsSpace.gutter, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: step == _Step.what ? 'Close' : 'Back',
                icon: Icon(step == _Step.what ? LucideIcons.x : LucideIcons.arrowLeft, color: DsColors.ink),
                onPressed: onBack,
              ),
              Expanded(child: Text('Host a plan', style: DsText.label)),
              DsBadge.soft(
                tier == HostTier.organizer ? (clubName ?? 'Organizer') : 'Member',
                color: tier == HostTier.organizer ? DsColors.violetSoft : DsColors.cream,
                fg: tier == HostTier.organizer ? DsColors.violet : DsColors.ink2,
                icon: tier == HostTier.organizer ? LucideIcons.badgeCheck : null,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 6),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: progress),
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) => LinearProgressIndicator(
                  value: v,
                  minHeight: 4,
                  backgroundColor: DsColors.border,
                  valueColor: const AlwaysStoppedAnimation(DsColors.terracotta),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.title, this.subtitle);

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20, top: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: DsText.title2),
        const SizedBox(height: 6),
        Text(subtitle, style: DsText.callout.c(DsColors.muted)),
      ],
    ),
  );
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.body,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String body;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: NytoPressable(
        onTap: onTap,
        scale: 0.98,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.07) : DsColors.card,
            borderRadius: BorderRadius.circular(DsRadius.lg),
            border: Border.all(color: selected ? color : DsColors.border, width: selected ? 2 : 1),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(DsRadius.sm)),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: DsText.label),
                    const SizedBox(height: 4),
                    Text(body, style: DsText.caption),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              DsSelectDot(selected: selected, color: color, check: true),
            ],
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    required this.hint,
    required this.maxLength,
    this.minLength = 0,
    this.lines = 1,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final int maxLength;

  /// Shortest text the server accepts; below it a hint says why Continue is off.
  final int minLength;
  final int lines;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(DsRadius.md),
      borderSide: BorderSide(color: c, width: w),
    );
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final short = minLength > 0 && value.text.trim().isNotEmpty && value.text.trim().length < minLength;
        return TextField(
          controller: controller,
          maxLength: maxLength,
          minLines: lines,
          maxLines: lines,
          textCapitalization: TextCapitalization.sentences,
          style: DsText.body.c(DsColors.ink),
          cursorColor: DsColors.terracotta,
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            filled: true,
            fillColor: DsColors.card,
            labelStyle: DsText.callout.c(DsColors.muted),
            floatingLabelStyle: DsText.labelSm.c(DsColors.terracotta),
            hintStyle: DsText.callout.c(DsColors.faint),
            counterStyle: DsText.micro.c(DsColors.faint),
            alignLabelWithHint: lines > 1,
            helperText: short ? 'At least $minLength characters' : null,
            helperStyle: DsText.micro.c(DsColors.muted),
            enabledBorder: border(DsColors.border),
            focusedBorder: border(DsColors.terracotta, 1.5),
          ),
        );
      },
    );
  }
}

class _WhenPicker extends StatelessWidget {
  const _WhenPicker({required this.value, required this.minLead, required this.maxLead, required this.onChanged});

  final DateTime? value;
  final Duration minLead;
  final Duration maxLead;
  final ValueChanged<DateTime> onChanged;

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final earliest = now.add(minLead);
    final latest = now.add(maxLead);
    final day = await showDatePicker(
      context: context,
      builder: _themed,
      initialDate: value ?? earliest,
      firstDate: DateTime(earliest.year, earliest.month, earliest.day),
      lastDate: latest,
    );
    if (day == null || !context.mounted) return;
    // Evenings are when most plans happen; start the clock at 7 PM.
    final time = await showTimePicker(
      context: context,
      builder: _themed,
      initialTime: value == null ? const TimeOfDay(hour: 19, minute: 0) : TimeOfDay.fromDateTime(value!),
    );
    if (time == null || !context.mounted) return;
    final picked = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    if (picked.isBefore(earliest) || picked.isAfter(latest)) {
      showDsToast(context, 'Pick a time at least ${minLead.inHours} hours from now.', icon: LucideIcons.clock);
      return;
    }
    onChanged(picked);
  }

  /// Material pickers in NYTO colours instead of the app's legacy theme.
  static Widget _themed(BuildContext context, Widget? child) {
    final base = Theme.of(context);
    return Theme(
      data: base.copyWith(
        colorScheme: base.colorScheme.copyWith(
          primary: DsColors.terracotta,
          onPrimary: Colors.white,
          surface: DsColors.canvas,
          onSurface: DsColors.ink,
          primaryContainer: DsColors.terracottaSoft,
          onPrimaryContainer: DsColors.ink,
          secondaryContainer: DsColors.terracottaSoft,
          onSecondaryContainer: DsColors.ink,
          tertiaryContainer: DsColors.cream,
          onTertiaryContainer: DsColors.ink,
          surfaceContainerHighest: DsColors.cream,
          outline: DsColors.border,
        ),
        textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: DsColors.terracotta)),
      ),
      child: child!,
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = value;
    return DsCard(
      onTap: () => _pick(context),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: DsColors.terracottaSoft, borderRadius: BorderRadius.circular(DsRadius.sm)),
            child: const Icon(LucideIcons.calendarDays, color: DsColors.terracotta),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(v == null ? 'Pick a date and time' : ExploreFormat.when(v), style: DsText.label),
                Text(v == null ? 'Tap to choose' : 'Tap to change', style: DsText.caption),
              ],
            ),
          ),
          const Icon(LucideIcons.chevronRight, size: 18, color: DsColors.faint),
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.value, required this.min, required this.max, required this.onChanged});

  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  /// Bigger plans step faster so 15→150 isn't 135 taps.
  int get _step => max > 20 ? 5 : 1;

  @override
  Widget build(BuildContext context) {
    void set(int v) {
      HapticFeedback.selectionClick();
      onChanged(v.clamp(min, max));
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        DsIconButton(LucideIcons.minus, size: 52, tooltip: 'Fewer', onTap: value > min ? () => set(value - _step) : null),
        SizedBox(
          width: 120,
          child: Column(
            children: [
              Text('$value', textAlign: TextAlign.center, style: DsText.figure.copyWith(fontSize: 44)),
              Text(value == 1 ? 'spot' : 'spots', style: DsText.caption),
            ],
          ),
        ),
        DsIconButton(LucideIcons.plus, size: 52, tooltip: 'More', onTap: value < max ? () => set(value + _step) : null),
      ],
    );
  }
}

class _PriceField extends StatefulWidget {
  const _PriceField({required this.value, required this.max, required this.onChanged});

  final int value;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  State<_PriceField> createState() => _PriceFieldState();
}

class _PriceFieldState extends State<_PriceField> {
  late final _c = TextEditingController(text: widget.value == 0 ? '' : '${widget.value}');

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final over = widget.value > widget.max;
    return TextField(
      controller: _c,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
      style: DsText.title3,
      cursorColor: DsColors.terracotta,
      onChanged: (s) => widget.onChanged(int.tryParse(s) ?? 0),
      decoration: InputDecoration(
        // Always visible: prefixText only appears once the field is focused.
        prefixIcon: Padding(
          padding: const EdgeInsets.only(left: 18, right: 6),
          child: Text('₹', style: DsText.title3.c(DsColors.muted)),
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
        hintText: '0',
        filled: true,
        fillColor: DsColors.card,
        helperText: 'Leave at 0 if guests pay at the venue. Max ${NytoFormat.inr(widget.max)}.',
        helperStyle: DsText.micro.c(DsColors.muted),
        helperMaxLines: 2,
        errorText: over ? 'Max ${NytoFormat.inr(widget.max)} per spot' : null,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DsRadius.md),
          borderSide: const BorderSide(color: DsColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DsRadius.md),
          borderSide: const BorderSide(color: DsColors.terracotta, width: 1.5),
        ),
      ),
    );
  }
}

class _PosterPicker extends StatelessWidget {
  const _PosterPicker({required this.selected, required this.onChanged});

  final String? selected;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 96,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: _posterChoices.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final url = _posterChoices[i];
          final on = url == selected;
          return NytoPressable(
            scale: 0.95,
            onTap: () => onChanged(on ? null : url),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 76,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(DsRadius.md),
                border: Border.all(color: on ? DsColors.terracotta : Colors.transparent, width: 3),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(DsRadius.md - 3),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    DsPhoto(url),
                    if (on)
                      const Align(
                        alignment: Alignment.topRight,
                        child: Padding(padding: EdgeInsets.all(4), child: DsSelectDot(selected: true, check: true)),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The plan card as guests will see it on Explore, building itself while the
/// host answers. Anything not answered yet shows as a soft placeholder, and
/// each answer slides into its place. Shrinks to a slim strip while typing so
/// the field stays in view.
class _LivePreview extends StatelessWidget {
  const _LivePreview({
    required this.compact,
    required this.category,
    required this.mode,
    required this.title,
    required this.venue,
    required this.area,
    required this.startsAt,
    required this.spots,
    required this.price,
    required this.poster,
  });

  final bool compact;
  final DsCategory? category;
  final PlanMode? mode;
  final String title;
  final String venue;
  final String? area;
  final DateTime? startsAt;
  final int? spots;
  final int price;
  final String? poster;

  static const _ease = Curves.easeOutCubic;
  static const _dur = Duration(milliseconds: 280);

  /// How much of the card is filled in, 0 → 1.
  double get _filled {
    var n = 0;
    if (category != null) n++;
    if (title.length >= 4) n++;
    if (startsAt != null) n++;
    if (area != null && venue.length >= 2) n++;
    if (mode != null) n++;
    return n / 5;
  }

  @override
  Widget build(BuildContext context) {
    final c = category;
    final photo = poster ?? c?.fallbackPhoto;
    final free = mode == PlanMode.findCompany || (mode == PlanMode.seats && price == 0);
    return Semantics(
      label: 'Preview of your plan',
      container: true,
      child: AnimatedContainer(
        duration: _dur,
        curve: _ease,
        height: compact ? 64 : 186,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(DsRadius.lg),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.10), blurRadius: 20, offset: const Offset(0, 8))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(DsRadius.lg),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Backdrop: brand gradient until a kind of plan is picked, then its photo fades in.
              const DecoratedBox(decoration: BoxDecoration(gradient: DsGradients.brand)),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 420),
                layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, ?current]),
                child: photo == null ? const SizedBox.expand() : DsPhoto(photo, key: ValueKey(photo), category: c),
              ),
              const DecoratedBox(decoration: BoxDecoration(gradient: DsGradients.photo)),
              Positioned(
                top: 12,
                left: 12,
                right: 12,
                child: AnimatedOpacity(
                  duration: _dur,
                  opacity: compact ? 0 : 1,
                  child: Row(
                    children: [
                      _swap(c == null ? const DsGlassPill('Live preview') : DsBadge(c.label, color: c.color, icon: c.icon)),
                      if (mode == PlanMode.findCompany) ...[const SizedBox(width: 8), const DsGlassPill('Find company')],
                      const Spacer(),
                      _Ring(value: _filled),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: compact ? 12 : 14,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!compact) ...[
                      _swap(
                        Text(
                          startsAt == null ? 'Pick a time' : ExploreFormat.when(startsAt!),
                          key: ValueKey(startsAt),
                          style: DsText.micro.c(startsAt == null ? Colors.white.withValues(alpha: 0.6) : DsColors.dateGold),
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    Text(
                      title.isEmpty ? 'Your plan’s name' : title,
                      maxLines: compact ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: (compact ? DsText.title3 : DsText.title2).c(
                        title.isEmpty ? Colors.white.withValues(alpha: 0.55) : Colors.white,
                      ),
                    ),
                    if (!compact) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(LucideIcons.mapPin, size: 13, color: Colors.white.withValues(alpha: 0.8)),
                          const SizedBox(width: 4),
                          Expanded(
                            child: _swap(
                              Text(
                                _place,
                                key: ValueKey(_place),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: DsText.micro.c(Colors.white.withValues(alpha: venue.isEmpty && area == null ? 0.6 : 0.9)),
                              ),
                            ),
                          ),
                          if (spots != null)
                            Text(
                              mode == null ? '${spots!} spots' : '${spots!} spots · ${free ? 'Free' : NytoFormat.inr(price)}',
                              style: DsText.micro.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String get _place {
    final v = venue;
    final a = area;
    if (v.isEmpty && a == null) return 'Pick a place';
    if (v.isEmpty) return a!;
    if (a == null) return v;
    return '$v · $a';
  }

  static Widget _swap(Widget child) => AnimatedSwitcher(
    duration: _dur,
    switchInCurve: _ease,
    transitionBuilder: (w, a) => FadeTransition(
      opacity: a,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.35), end: Offset.zero).animate(a),
        child: w,
      ),
    ),
    layoutBuilder: (current, previous) => Stack(alignment: Alignment.centerLeft, children: [...previous, ?current]),
    child: child,
  );
}

/// How complete the card is: a small ring that fills as answers land.
class _Ring extends StatelessWidget {
  const _Ring({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value),
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
      builder: (_, v, __) => SizedBox(
        width: 30,
        height: 30,
        child: Stack(
          alignment: Alignment.center,
          children: [
            CircularProgressIndicator(
              value: v,
              strokeWidth: 3,
              backgroundColor: Colors.white.withValues(alpha: 0.25),
              valueColor: const AlwaysStoppedAnimation(Colors.white),
            ),
            if (v >= 0.999) const Icon(LucideIcons.check, size: 14, color: Colors.white),
          ],
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: DsColors.cream, borderRadius: BorderRadius.circular(DsRadius.md)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: DsColors.ink2),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: DsText.caption.c(DsColors.ink2))),
      ],
    ),
  );
}

class _Problem extends StatelessWidget {
  const _Problem({required this.message, required this.action, required this.onTap});

  final String message;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(LucideIcons.calendarPlus, size: 40, color: DsColors.faint),
          const SizedBox(height: 14),
          Text(message, textAlign: TextAlign.center, style: DsText.callout),
          const SizedBox(height: 18),
          DsButton(action, style: DsButtonStyle.outline, size: DsButtonSize.md, onTap: onTap),
        ],
      ),
    ),
  );
}

/// At the hosting limit: not a dead end, but your live plans, one tap from
/// managing each, and when the next slot opens.
class _AtLimit extends StatefulWidget {
  const _AtLimit({required this.max});

  final int max;

  @override
  State<_AtLimit> createState() => _AtLimitState();
}

class _AtLimitState extends State<_AtLimit> {
  late Future<List<HostedPlan>> _plans = _load();

  Future<List<HostedPlan>> _load() async {
    final book = await passesRepository.load();
    return [
      for (final h in book.hosted)
        if (h.phase != HostedPhase.ended) h,
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  Future<void> _open(HostedPlan h) async {
    await HostedPlanScreen.open(context, h.planId);
    if (mounted) setState(() => _plans = _load());
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 8, DsSpace.gutter, 32),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: IconButton(
            tooltip: 'Close',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(LucideIcons.x, color: DsColors.ink),
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(gradient: DsGradients.brand, borderRadius: BorderRadius.circular(18)),
            child: const Icon(LucideIcons.calendarCheck, color: Colors.white, size: 26),
          ),
        ),
        const SizedBox(height: 18),
        Text('All ${widget.max} of your plans are live', style: DsText.title2),
        const SizedBox(height: 8),
        Text(
          'You can host ${widget.max} at a time, so each one gets your full attention. A slot opens as soon as one of them happens.',
          style: DsText.callout,
        ),
        const SizedBox(height: 24),
        FutureBuilder<List<HostedPlan>>(
          future: _plans,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return Column(
                children: [
                  for (var i = 0; i < widget.max; i++) ...[const DsSkeleton(height: 84, radius: DsRadius.lg), const SizedBox(height: 12)],
                ],
              );
            }
            final plans = snap.data ?? const <HostedPlan>[];
            if (plans.isEmpty) return const SizedBox.shrink();
            final next = plans.first.startsAt.toLocal();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final h in plans) ...[_LivePlanRow(plan: h, onTap: () => _open(h)), const SizedBox(height: 12)],
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(LucideIcons.clock, size: 15, color: DsColors.terracotta),
                    const SizedBox(width: 8),
                    Expanded(child: Text('Next slot opens after ${ExploreFormat.when(next)}', style: DsText.caption.c(DsColors.ink2))),
                  ],
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _LivePlanRow extends StatelessWidget {
  const _LivePlanRow({required this.plan, required this.onTap});

  final HostedPlan plan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final live = plan.phase == HostedPhase.live;
    return Semantics(
      button: true,
      label: 'Manage ${plan.title}',
      child: NytoPressable(
        onTap: onTap,
        child: DsCard(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(DsRadius.md),
                child: SizedBox(width: 64, height: 64, child: DsPhoto(plan.coverImageUrl, category: plan.category)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      plan.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: DsText.headline.copyWith(fontSize: 15, height: 1.25),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      live ? 'Happening now' : ExploreFormat.when(plan.startsAt.toLocal()),
                      style: DsText.caption.c(live ? DsColors.emeraldDeep : DsColors.muted),
                    ),
                    const SizedBox(height: 3),
                    Text('${plan.sold} of ${plan.capacity} going', style: DsText.caption.copyWith(fontSize: 12)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(LucideIcons.chevronRight, size: 20, color: DsColors.faint),
            ],
          ),
        ),
      ),
    );
  }
}
