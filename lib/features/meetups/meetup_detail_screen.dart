import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/domain/meetup.dart';
import 'package:nyto_app/features/meetups/meetup_checkout_screen.dart';
import 'package:nyto_app/features/meetups/meetup_group_screen.dart';
import 'package:nyto_app/features/meetups/meetup_pass_screen.dart';
import 'package:nyto_app/features/verification/verify_identity_hub_screen.dart';

/// Server-side meetup hold (`PENDING_PAYMENT_TTL_MS` in the backend).
const _meetupHold = Duration(minutes: 15);

/// Guests can release a free spot until this long before the start.
const _releaseCutoff = Duration(hours: 3);

/// Where the viewer stands with this meetup. Drives the hero tag, the status
/// card and the one action in the sticky bar.
enum _Phase { open, pending, going, full, ended, cancelled, closed }

_Phase _phaseOf(Meetup m) {
  if (m.iAmIn) return _Phase.going;
  if (m.status == 'CANCELLED') return _Phase.cancelled;
  if (m.status == 'COMPLETED' || !m.startsAt.isAfter(DateTime.now())) {
    return _Phase.ended;
  }
  if (m.status != 'PUBLISHED') return _Phase.closed;
  if (m.myRegistration?.status == 'PENDING_PAYMENT') return _Phase.pending;
  if (m.isFull) return _Phase.full;
  return _Phase.open;
}

/// "7:30 PM" in local time.
String _clock(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m ${d.hour < 12 ? 'AM' : 'PM'}';
}

String _timeRange(Meetup m) {
  final start = m.startsAt.toLocal();
  final end = m.endsAt?.toLocal();
  return end == null ? _clock(start) : '${_clock(start)} – ${_clock(end)}';
}

/// "Today" / "Tomorrow" / "In 3 days" — null beyond a week or in the past.
String? _relative(DateTime start) {
  final now = DateTime.now();
  final days = DateTime(
    start.year,
    start.month,
    start.day,
  ).difference(DateTime(now.year, now.month, now.day)).inDays;
  if (days < 0 || days > 6) return null;
  if (days == 0) return 'Today';
  if (days == 1) return 'Tomorrow';
  return 'In $days days';
}

Widget _reveal(BuildContext context, int index, Widget child) {
  if (MediaQuery.disableAnimationsOf(context)) return child;
  return NytoReveal(index: index, child: child);
}

class MeetupDetailScreen extends StatefulWidget {
  const MeetupDetailScreen({
    super.key,
    required this.meetupId,
    this.fromGroupId,
  });

  final String meetupId;

  /// Set when opened from that group’s page: tapping the group goes back
  /// instead of stacking another copy of it.
  final String? fromGroupId;

  @override
  State<MeetupDetailScreen> createState() => _MeetupDetailScreenState();
}

class _MeetupDetailScreenState extends State<MeetupDetailScreen> {
  Meetup? _meetup;
  bool _loading = true;
  bool _busy = false;
  bool _releasing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final res = await meetupsApi.get(widget.meetupId);
      final raw = res['meetup'];
      if (!mounted) return;
      setState(() {
        _meetup = raw is Map<String, dynamic> ? Meetup.fromJson(raw) : null;
        _error = _meetup == null ? 'This meetup is no longer available.' : null;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        if (!quiet || _meetup == null) _error = e.message;
        _loading = false;
      });
      if (quiet && _meetup != null) {
        showNytoToast(context, e.message, error: true);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        if (!quiet || _meetup == null) {
          _error =
              'We couldn’t reach NYTO. Check your connection and try again.';
        }
        _loading = false;
      });
    }
  }

  /// Earliest honest end of the payment hold. The server starts the clock at
  /// `createdAt`; `holdExpiresInMs` guards against a skewed device clock.
  DateTime? _holdDeadline(Map<String, dynamic> res, Map<String, dynamic> reg) {
    final now = DateTime.now();
    final ms = res['holdExpiresInMs'];
    final fromServer = ms is int ? now.add(Duration(milliseconds: ms)) : null;
    final created = DateTime.tryParse(reg['createdAt'] as String? ?? '');
    final fromCreated = created?.toLocal().add(_meetupHold);
    if (fromCreated != null &&
        fromCreated.isAfter(now) &&
        (fromServer == null || fromCreated.isBefore(fromServer))) {
      return fromCreated;
    }
    return fromServer;
  }

  Future<void> _register() async {
    final meetup = _meetup;
    if (meetup == null || _busy) return;
    setState(() => _busy = true);
    try {
      final res = await meetupsApi.register(meetup.id);
      final regRaw = res['registration'];
      final meetupRaw = res['meetup'];
      final fresh = meetupRaw is Map<String, dynamic>
          ? Meetup.fromJson(meetupRaw)
          : meetup;
      if (!mounted) return;
      setState(() => _meetup = fresh);
      if (regRaw is! Map<String, dynamic>) {
        showNytoToast(
          context,
          'Something went wrong on our side. Pull down to refresh.',
          error: true,
        );
        return;
      }
      final reg = MeetupRegistration.fromJson(regRaw);

      if (reg.status == 'PENDING_PAYMENT') {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => MeetupCheckoutScreen(
              meetup: fresh,
              registrationId: reg.id,
              holdExpiresAt: _holdDeadline(res, regRaw),
            ),
          ),
        );
      } else {
        HapticFeedback.mediumImpact();
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => MeetupPassScreen(
              meetup: fresh,
              registration: reg,
              justBooked: true,
            ),
          ),
        );
      }
      if (mounted) await _load(quiet: true);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 403 &&
          e.message.toLowerCase().contains('verification')) {
        setState(() => _busy = false);
        final verified = await openVerificationGate(
          context,
          reason:
              'Everyone at a NYTO meetup is verified. It takes about two minutes, once.',
        );
        if (verified && mounted) await _register();
        return;
      }
      showNytoToast(context, e.message, error: true);
      await _load(quiet: true);
    } catch (_) {
      if (!mounted) return;
      showNytoToast(
        context,
        'We couldn’t reach NYTO. Check your connection and try again.',
        error: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openPass(Meetup meetup) {
    final reg = meetup.myRegistration;
    if (reg == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MeetupPassScreen(meetup: meetup, registration: reg),
      ),
    );
  }

  void _openGroup(Meetup meetup) {
    if (meetup.groupId.isEmpty) return;
    if (widget.fromGroupId == meetup.groupId) {
      Navigator.of(context).pop();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MeetupGroupScreen(
          groupId: meetup.groupId,
          fromMeetupId: meetup.id,
        ),
      ),
    );
  }

  bool _canRelease(Meetup m) {
    final reg = m.myRegistration;
    return m.isFree &&
        reg != null &&
        reg.status == 'CONFIRMED' &&
        m.startsAt.difference(DateTime.now()) > _releaseCutoff;
  }

  Future<void> _confirmRelease(Meetup meetup) async {
    final reg = meetup.myRegistration;
    if (reg == null || _releasing) return;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: NytoColors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(NytoRadius.sheet),
        ),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            NytoSpace.xl,
            NytoSpace.xl,
            NytoSpace.xl,
            NytoSpace.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Release your spot?', style: NytoText.title2),
              const SizedBox(height: NytoSpace.xs),
              Text(
                'Someone else can take it. You can register again later if spots are still open.',
                style: NytoText.callout,
              ),
              const SizedBox(height: NytoSpace.xl),
              NytoButton.destructive(
                label: 'Release my spot',
                onPressed: () => Navigator.of(ctx).pop(true),
              ),
              const SizedBox(height: NytoSpace.xs),
              NytoButton.secondary(
                label: 'Keep my spot',
                onPressed: () => Navigator.of(ctx).pop(false),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _releasing = true);
    try {
      await meetupsApi.cancel(reg.id);
      if (!mounted) return;
      showNytoToast(context, 'Your spot is released.');
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) showNytoToast(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        showNytoToast(
          context,
          'We couldn’t reach NYTO. Your spot is still yours — try again.',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _releasing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final meetup = _meetup;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: NytoColors.surfaceElevated,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: NytoColors.ground,
        body: AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          child: _loading && meetup == null
              ? const _DetailSkeleton(key: ValueKey('loading'))
              : meetup == null
              ? _DetailError(
                  key: const ValueKey('error'),
                  message: _error ?? 'This meetup is no longer available.',
                  onRetry: _load,
                )
              : _DetailBody(
                  key: const ValueKey('body'),
                  meetup: meetup,
                  busy: _busy,
                  releasing: _releasing,
                  canRelease: _canRelease(meetup),
                  onRefresh: () => _load(quiet: true),
                  onRegister: _register,
                  onOpenPass: () => _openPass(meetup),
                  onOpenGroup: () => _openGroup(meetup),
                  onRelease: () => _confirmRelease(meetup),
                ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Body
// ═══════════════════════════════════════════════════════════════════════════

class _DetailBody extends StatelessWidget {
  const _DetailBody({
    super.key,
    required this.meetup,
    required this.busy,
    required this.releasing,
    required this.canRelease,
    required this.onRefresh,
    required this.onRegister,
    required this.onOpenPass,
    required this.onOpenGroup,
    required this.onRelease,
  });

  final Meetup meetup;
  final bool busy;
  final bool releasing;
  final bool canRelease;
  final Future<void> Function() onRefresh;
  final VoidCallback onRegister;
  final VoidCallback onOpenPass;
  final VoidCallback onOpenGroup;
  final VoidCallback onRelease;

  @override
  Widget build(BuildContext context) {
    final m = meetup;
    final phase = _phaseOf(m);
    final description = m.description?.trim() ?? '';
    final hasGroup = (m.groupName ?? '').isNotEmpty && m.groupId.isNotEmpty;
    var i = 0;

    return Column(
      children: [
        Expanded(
          child: _StatusBarVeil(child: RefreshIndicator(
            color: NytoColors.cta,
            backgroundColor: NytoColors.surfaceElevated,
            onRefresh: onRefresh,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              slivers: [
                SliverToBoxAdapter(
                  child: _Hero(meetup: m, phase: phase),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    NytoSpace.gutter,
                    NytoSpace.xl,
                    NytoSpace.gutter,
                    NytoSpace.section,
                  ),
                  sliver: SliverList.list(
                    children: [
                      if (_StatusCard.shows(phase)) ...[
                        _reveal(
                          context,
                          i++,
                          _StatusCard(
                            meetup: m,
                            phase: phase,
                            canRelease: canRelease,
                            releasing: releasing,
                            onOpenPass: onOpenPass,
                            onRelease: onRelease,
                          ),
                        ),
                        const SizedBox(height: NytoSpace.md),
                      ],
                      _reveal(
                        context,
                        i++,
                        _DetailsCard(
                          meetup: m,
                          phase: phase,
                          onOpenGroup: hasGroup ? onOpenGroup : null,
                        ),
                      ),
                      if (m.capacity > 0) ...[
                        const SizedBox(height: NytoSpace.md),
                        _reveal(context, i++, _SpotsCard(meetup: m)),
                      ],
                      if (description.isNotEmpty) ...[
                        const SizedBox(height: NytoSpace.section),
                        _reveal(
                          context,
                          i++,
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const NytoSectionHeader(
                                title: 'About this meetup',
                              ),
                              const SizedBox(height: NytoSpace.sm),
                              Text(description, style: NytoText.body),
                            ],
                          ),
                        ),
                      ],
                      if (!m.isFree) ...[
                        const SizedBox(height: NytoSpace.section),
                        _reveal(context, i++, _PriceCard(pricing: m.pricing)),
                      ],
                      const SizedBox(height: NytoSpace.section),
                      _reveal(context, i++, _GoodToKnow(meetup: m)),
                    ],
                  ),
                ),
              ],
            ),
          )),
        ),
        _ActionBar(
          meetup: m,
          phase: phase,
          busy: busy,
          onRegister: onRegister,
          onOpenPass: onOpenPass,
        ),
      ],
    );
  }
}

// ── Hero ────────────────────────────────────────────────────────────────────

class _Hero extends StatelessWidget {
  const _Hero({required this.meetup, required this.phase});

  final Meetup meetup;
  final _Phase phase;

  @override
  Widget build(BuildContext context) {
    final m = meetup;
    final start = m.startsAt.toLocal();
    final rel = phase == _Phase.ended ? null : _relative(start);
    final top = MediaQuery.paddingOf(context).top;
    final group = m.groupName?.trim() ?? '';
    final category = m.category?.trim() ?? '';

    final phaseTag = switch (phase) {
      _Phase.going => const NytoTag(
        'You’re in',
        tone: NytoTagTone.onDark,
        icon: Icons.check_rounded,
      ),
      _Phase.pending => const NytoTag(
        'Payment pending',
        tone: NytoTagTone.onDark,
        icon: Icons.timer_outlined,
      ),
      _Phase.full => const NytoTag('Full', tone: NytoTagTone.onDark),
      _Phase.ended => const NytoTag('Ended', tone: NytoTagTone.onDark),
      _Phase.cancelled => const NytoTag(
        'Cancelled',
        tone: NytoTagTone.onDark,
        icon: Icons.block_rounded,
      ),
      _Phase.closed => const NytoTag(
        'Registration closed',
        tone: NytoTagTone.onDark,
      ),
      _Phase.open => null,
    };

    return Container(
      decoration: const BoxDecoration(
        gradient: NytoGradients.cinematic,
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(NytoRadius.sheet),
        ),
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(
          bottom: Radius.circular(NytoRadius.sheet),
        ),
        child: Stack(
          children: [
            // Soft light falling across the top right — depth, not decor.
            Positioned(
              top: -90,
              right: -70,
              child: IgnorePointer(
                child: Container(
                  width: 280,
                  height: 280,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        NytoColors.ctaSoft.withValues(alpha: 0.38),
                        NytoColors.ctaSoft.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                NytoSpace.gutter - 2,
                top + NytoSpace.xs,
                NytoSpace.gutter,
                NytoSpace.xxl,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const NytoBackButton(onDark: true),
                      const Spacer(),
                      if (category.isNotEmpty)
                        NytoTag(category, tone: NytoTagTone.onDark),
                    ],
                  ),
                  const SizedBox(height: NytoSpace.xxl),
                  if (group.isNotEmpty) ...[
                    Text(
                      group.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: NytoText.eyebrow.copyWith(
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    ),
                    const SizedBox(height: NytoSpace.xs),
                  ],
                  Semantics(
                    header: true,
                    child: Text(
                      m.title,
                      style: NytoText.display.copyWith(
                        color: Colors.white,
                        fontSize: m.title.length > 42 ? 32 : 38,
                      ),
                    ),
                  ),
                  const SizedBox(height: NytoSpace.xl),
                  Row(
                    children: [
                      _HeroDateTile(start: start),
                      const SizedBox(width: NytoSpace.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              NytoFormat.dayDate(start),
                              style: NytoText.headline.copyWith(
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _timeRange(m),
                              style: NytoText.footnote.copyWith(
                                color: Colors.white.withValues(alpha: 0.78),
                              ),
                            ),
                            if (m.publicLocation.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                m.publicLocation,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: NytoText.footnote.copyWith(
                                  color: Colors.white.withValues(alpha: 0.78),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: NytoSpace.lg),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (phaseTag != null) phaseTag,
                      if (rel != null)
                        NytoTag(
                          rel,
                          tone: NytoTagTone.onDark,
                          icon: Icons.schedule_rounded,
                        ),
                      NytoTag(
                        m.isFree ? 'Free' : NytoFormat.inr(m.pricing.total),
                        tone: NytoTagTone.onDark,
                        icon: m.isFree
                            ? Icons.local_activity_outlined
                            : Icons.confirmation_number_outlined,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroDateTile extends StatelessWidget {
  const _HeroDateTile({required this.start});

  final DateTime start;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: 60,
        height: 70,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(NytoRadius.input),
          border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              NytoFormat.weekdayShort(start).toUpperCase(),
              style: NytoText.eyebrow.copyWith(
                fontSize: 10,
                letterSpacing: 1.2,
                color: NytoColors.ctaTint,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${start.day}',
              style: NytoText.title2.copyWith(
                color: Colors.white,
                fontSize: 26,
                height: 1,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              NytoFormat.monthShort(start).toUpperCase(),
              style: NytoText.eyebrow.copyWith(
                fontSize: 10,
                letterSpacing: 1,
                color: Colors.white.withValues(alpha: 0.72),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Status card ─────────────────────────────────────────────────────────────

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.meetup,
    required this.phase,
    required this.canRelease,
    required this.releasing,
    required this.onOpenPass,
    required this.onRelease,
  });

  final Meetup meetup;
  final _Phase phase;
  final bool canRelease;
  final bool releasing;
  final VoidCallback onOpenPass;
  final VoidCallback onRelease;

  static bool shows(_Phase p) => p != _Phase.open;

  @override
  Widget build(BuildContext context) {
    final (
      IconData icon,
      String title,
      String body,
      bool accent,
    ) = switch (phase) {
      _Phase.going => (
        Icons.check_circle_rounded,
        meetup.myRegistration?.status == 'ATTENDED'
            ? 'You were there'
            : 'You’re in',
        meetup.myRegistration?.status == 'ATTENDED'
            ? 'Checked in at the door. Your pass and the group chat stay open.'
            : 'Your pass has the entry code and the exact spot. The group chat is open.',
        true,
      ),
      _Phase.pending => (
        Icons.timer_outlined,
        'Finish paying to keep your spot',
        'Spots are held for 15 minutes while you pay. If the hold runs out, register again.',
        false,
      ),
      _Phase.full => (
        Icons.event_seat_outlined,
        'This meetup is full',
        'Every spot is taken. Spots open up only if someone releases theirs.',
        false,
      ),
      _Phase.ended => (
        Icons.history_rounded,
        'This meetup has ended',
        'Registration is closed. See what the group has coming up next.',
        false,
      ),
      _Phase.cancelled => (
        Icons.block_rounded,
        'This meetup was cancelled',
        'The host called it off. Nothing more to do here.',
        false,
      ),
      _Phase.closed => (
        Icons.lock_outline_rounded,
        'Registration is closed',
        'The host isn’t taking new registrations for this meetup.',
        false,
      ),
      _Phase.open => (Icons.info_outline_rounded, '', '', false),
    };

    return Semantics(
      container: true,
      liveRegion: true,
      child: NytoCard(
        color: accent ? NytoColors.ctaTint : null,
        flat: accent,
        padding: const EdgeInsets.all(NytoSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  icon,
                  size: 22,
                  color: accent ? NytoColors.cta : NytoColors.headline,
                ),
                const SizedBox(width: NytoSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: NytoText.bodyStrong.copyWith(
                          color: accent
                              ? NytoColors.ctaDeep
                              : NytoColors.headline,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        body,
                        style: NytoText.footnote.copyWith(
                          color: accent
                              ? NytoColors.ctaDeep
                              : NytoColors.subtext,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (phase == _Phase.going && canRelease) ...[
              const SizedBox(height: NytoSpace.xs),
              Padding(
                padding: const EdgeInsets.only(left: 34),
                child: NytoButton.text(
                  label: releasing
                      ? 'Releasing…'
                      : 'Can’t make it? Release your spot',
                  loading: releasing,
                  size: NytoButtonSize.small,
                  onPressed: onRelease,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Details ─────────────────────────────────────────────────────────────────

class _DetailsCard extends StatelessWidget {
  const _DetailsCard({
    required this.meetup,
    required this.phase,
    this.onOpenGroup,
  });

  final Meetup meetup;
  final _Phase phase;
  final VoidCallback? onOpenGroup;

  @override
  Widget build(BuildContext context) {
    final m = meetup;
    final start = m.startsAt.toLocal();
    final exact = m.exactLocation?.trim() ?? '';
    final showExact = m.iAmIn && exact.isNotEmpty;
    final venue = m.venueName?.trim() ?? '';
    final groupName = m.groupName?.trim() ?? '';
    final host = groupName.isNotEmpty
        ? groupName
        : (m.hostLabel?.trim().isNotEmpty ?? false)
        ? m.hostLabel!.trim()
        : null;

    final rows = <Widget>[
      _DetailRow(
        icon: Icons.calendar_today_rounded,
        label: 'When',
        value: '${NytoFormat.dayDate(start)} · ${_timeRange(m)}',
        note:
            phase == _Phase.going ||
                phase == _Phase.open ||
                phase == _Phase.pending
            ? 'Arrive 10 minutes early to meet the group.'
            : null,
      ),
      if (venue.isNotEmpty)
        _DetailRow(
          icon: Icons.storefront_outlined,
          label: 'Venue',
          value: venue,
        ),
      _DetailRow(
        icon: showExact
            ? Icons.location_on_rounded
            : Icons.location_on_outlined,
        label: showExact ? 'Exact spot' : 'Where',
        value: showExact
            ? exact
            : (m.publicLocation.isNotEmpty ? m.publicLocation : 'Hyderabad'),
        note: showExact
            ? 'Only shared with people who are going.'
            : m.iAmIn
            ? null
            : 'The exact spot is shared once you’re registered.',
        accentNote: showExact,
      ),
      if (host != null)
        _DetailRow(
          icon: Icons.person_outline_rounded,
          label: 'Hosted by',
          value: host,
          note: onOpenGroup != null ? 'See the group and its other meetups' : null,
          onTap: onOpenGroup,
        ),
    ];

    return NytoCard(
      padding: const EdgeInsets.symmetric(
        horizontal: NytoSpace.md,
        vertical: NytoSpace.xxs,
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const NytoDivider(indent: 52),
            rows[i],
          ],
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    this.note,
    this.accentNote = false,
    this.onTap,
  });

  final VoidCallback? onTap;
  final IconData icon;
  final String label;
  final String value;
  final String? note;
  final bool accentNote;

  @override
  Widget build(BuildContext context) {
    final row = MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: NytoSpace.sm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NytoIconTile(icon: icon, size: 38),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: NytoText.caption),
                  const SizedBox(height: 2),
                  Text(value, style: NytoText.bodyStrong),
                  if (note != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      note!,
                      style: NytoText.footnote.copyWith(
                        fontWeight: FontWeight.w400,
                        color: accentNote ? NytoColors.cta : NytoColors.subtext,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (onTap != null)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Icon(
                  Icons.chevron_right_rounded,
                  color: NytoColors.muted,
                ),
              ),
          ],
        ),
      ),
    );
    if (onTap == null) return row;
    return Semantics(
      button: true,
      child: InkWell(onTap: onTap, child: row),
    );
  }
}

class _SpotsCard extends StatelessWidget {
  const _SpotsCard({required this.meetup});

  final Meetup meetup;

  @override
  Widget build(BuildContext context) {
    final m = meetup;
    final taken = m.seatsTaken.clamp(0, m.capacity);
    final fraction = m.capacity == 0 ? 0.0 : taken / m.capacity;
    final left = m.isFull
        ? 'Full'
        : m.seatsLeft == 1
        ? '1 spot left'
        : '${m.seatsLeft} spots left';
    final going = taken == 0
        ? 'Be the first to register'
        : taken == 1
        ? '1 person going'
        : '$taken people going';

    return Semantics(
      label: '$going. $left of ${m.capacity}.',
      excludeSemantics: true,
      child: NytoCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(going, style: NytoText.bodyStrong)),
                NytoTag(
                  left,
                  tone: m.isFull
                      ? NytoTagTone.neutral
                      : m.seatsLeft <= 5
                      ? NytoTagTone.ink
                      : NytoTagTone.accent,
                  dense: true,
                ),
              ],
            ),
            const SizedBox(height: NytoSpace.sm),
            ClipRRect(
              borderRadius: BorderRadius.circular(NytoRadius.pill),
              child: SizedBox(
                height: 6,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const ColoredBox(color: NytoColors.surfaceSoft),
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: fraction),
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 600),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, __) => FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: v.clamp(0.0, 1.0),
                        child: const ColoredBox(color: NytoColors.cta),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: NytoSpace.xs),
            Text(
              'Kept small on purpose — up to ${m.capacity} people.',
              style: NytoText.caption,
            ),
          ],
        ),
      ),
    );
  }
}

class _PriceCard extends StatelessWidget {
  const _PriceCard({required this.pricing});

  final MeetupPricing pricing;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const NytoSectionHeader(title: 'Price'),
        const SizedBox(height: NytoSpace.sm),
        NytoCard(
          child: Column(
            children: [
              _PriceLine('Ticket', NytoFormat.inr(pricing.seatSubtotal)),
              const SizedBox(height: NytoSpace.xs),
              _PriceLine('GST (5%)', NytoFormat.inr(pricing.gst)),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: NytoSpace.sm),
                child: NytoDivider(),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(child: Text('Total', style: NytoText.bodyStrong)),
                  Text(NytoFormat.inr(pricing.total), style: NytoText.figure),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PriceLine extends StatelessWidget {
  const _PriceLine(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label, style: NytoText.callout)),
        Text(value, style: NytoText.body),
      ],
    );
  }
}

class _GoodToKnow extends StatelessWidget {
  const _GoodToKnow({required this.meetup});

  final Meetup meetup;

  @override
  Widget build(BuildContext context) {
    final items = <(IconData, String, String)>[
      (
        Icons.verified_user_outlined,
        'Verified guests only',
        'Everyone who registers has verified their identity with NYTO.',
      ),
      (
        Icons.qr_code_2_rounded,
        'Your pass is your entry',
        'Show the entry code on your pass when you arrive.',
      ),
      (
        Icons.forum_outlined,
        'Group chat opens when you register',
        'Say hello, sort out who’s bringing what, find each other on the day.',
      ),
      if (!meetup.isFree)
        (
          Icons.receipt_long_outlined,
          'Tickets can’t be refunded in the app yet',
          'If plans change, contact NYTO support from your profile.',
        )
      else
        (
          Icons.event_available_outlined,
          'Plans change',
          'Free spots can be released up to 3 hours before the start.',
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const NytoSectionHeader(title: 'Good to know'),
        const SizedBox(height: NytoSpace.md),
        for (final (icon, title, body) in items)
          Padding(
            padding: const EdgeInsets.only(bottom: NytoSpace.md),
            child: MergeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 22, color: NytoColors.headline),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: NytoText.bodyStrong),
                        const SizedBox(height: 2),
                        Text(body, style: NytoText.callout),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ── Sticky action bar ───────────────────────────────────────────────────────

class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.meetup,
    required this.phase,
    required this.busy,
    required this.onRegister,
    required this.onOpenPass,
  });

  final Meetup meetup;
  final _Phase phase;
  final bool busy;
  final VoidCallback onRegister;
  final VoidCallback onOpenPass;

  @override
  Widget build(BuildContext context) {
    final m = meetup;
    final bottom = MediaQuery.paddingOf(context).bottom;

    final (
      String label,
      VoidCallback? action,
      IconData? icon,
    ) = switch (phase) {
      _Phase.going => (
        'View pass',
        onOpenPass,
        Icons.confirmation_number_outlined,
      ),
      _Phase.pending => ('Finish payment', onRegister, null),
      _Phase.open => (m.isFree ? 'Register' : 'Get ticket', onRegister, null),
      _Phase.full => ('Full', null, null),
      _Phase.ended => ('Ended', null, null),
      _Phase.cancelled => ('Cancelled', null, null),
      _Phase.closed => ('Closed', null, null),
    };

    final String price;
    final String caption;
    if (phase == _Phase.going) {
      price = 'You’re in';
      caption =
          '${NytoFormat.dayDate(m.startsAt.toLocal())} · ${_clock(m.startsAt.toLocal())}';
    } else if (m.isFree) {
      price = 'Free';
      caption = 'No ticket needed';
    } else {
      price = NytoFormat.inr(m.pricing.total);
      caption = 'incl. ${NytoFormat.inr(m.pricing.gst)} GST';
    }

    return Container(
      padding: EdgeInsets.fromLTRB(
        NytoSpace.gutter,
        NytoSpace.sm,
        NytoSpace.gutter,
        NytoSpace.sm + bottom,
      ),
      decoration: const BoxDecoration(
        color: NytoColors.surfaceElevated,
        border: Border(top: BorderSide(color: NytoColors.border)),
        boxShadow: NytoShadow.float,
      ),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    price,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: phase == _Phase.going
                        ? NytoText.title3.copyWith(color: NytoColors.cta)
                        : NytoText.figure,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: NytoText.caption,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: NytoSpace.md),
          Expanded(
            flex: 5,
            child: NytoButton(
              label: label,
              icon: icon,
              loading: busy,
              onPressed: action,
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Loading & error
// ═══════════════════════════════════════════════════════════════════════════

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(NytoRadius.sm),
      ),
    );
    return Semantics(
      label: 'Loading meetup',
      child: ListView(
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          Container(
            padding: EdgeInsets.fromLTRB(
              NytoSpace.gutter - 2,
              top + NytoSpace.xs,
              NytoSpace.gutter,
              NytoSpace.xxl,
            ),
            decoration: const BoxDecoration(
              gradient: NytoGradients.cinematic,
              borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(NytoRadius.sheet),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const NytoBackButton(onDark: true),
                const SizedBox(height: NytoSpace.xxl),
                bar(120, 11),
                const SizedBox(height: NytoSpace.sm),
                bar(260, 34),
                const SizedBox(height: NytoSpace.xs),
                bar(180, 34),
                const SizedBox(height: NytoSpace.xl),
                Row(
                  children: [
                    bar(60, 70),
                    const SizedBox(width: NytoSpace.md),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        bar(110, 16),
                        const SizedBox(height: NytoSpace.xs),
                        bar(150, 12),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.all(NytoSpace.gutter),
            child: Column(
              children: [
                NytoSkeleton(height: 200, radius: NytoRadius.card),
                SizedBox(height: NytoSpace.md),
                NytoSkeleton(height: 96, radius: NytoRadius.card),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailError extends StatelessWidget {
  const _DetailError({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(NytoSpace.sm, NytoSpace.xxs, 0, 0),
              child: NytoBackButton(),
            ),
            Expanded(
              child: Center(
                child: NytoEmptyState(
                  icon: Icons.event_busy_outlined,
                  title: 'Couldn’t open this meetup',
                  message: message,
                  actionLabel: 'Try again',
                  onAction: onRetry,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fades a linen strip in behind the status bar once the page scrolls past
/// the dark hero, so the clock and battery stay readable over content.
class _StatusBarVeil extends StatefulWidget {
  const _StatusBarVeil({required this.child});

  final Widget child;

  @override
  State<_StatusBarVeil> createState() => _StatusBarVeilState();
}

class _StatusBarVeilState extends State<_StatusBarVeil> {
  bool _show = false;

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    final show = n.metrics.pixels > 280;
    if (show != _show) setState(() => _show = show);
    // Handled here; keep the app-wide veil off this dark-hero page.
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (_show ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light)
          .copyWith(statusBarColor: Colors.transparent),
      child: Stack(
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: widget.child,
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: top,
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: _show ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: const ColoredBox(color: NytoColors.ground),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
