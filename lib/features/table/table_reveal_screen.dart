import 'dart:async';

import 'package:flutter/material.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/table/table_chat_screen.dart';
import 'package:nyto_app/features/table/table_detail_screen.dart'
    show dietaryLabel, parseMenuCourses;

/// Table reveal — live tablemates, menu and countdown from
/// `/bookings/:id/reveal`. First names unlock 24 hours before the night.
class TableRevealScreen extends StatefulWidget {
  const TableRevealScreen({
    super.key,
    required this.bookingId,
    this.tableId,
    this.venueName = 'Your table',
  });

  final String bookingId;
  final String? tableId;
  final String venueName;

  @override
  State<TableRevealScreen> createState() => _TableRevealScreenState();
}

class _TableRevealScreenState extends State<TableRevealScreen> {
  Timer? _timer;
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _reveal;

  /// Start time — from `startsAt`, else derived from `msUntilStart` at load.
  DateTime? _startsAt;
  Duration _remaining = Duration.zero;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await bookingsApi
          .reveal(widget.bookingId)
          .timeout(const Duration(seconds: 10));
      final reveal = res['reveal'];
      if (reveal is! Map<String, dynamic>) {
        throw StateError('The reveal details are missing from the response.');
      }
      final ms = (reveal['msUntilStart'] as num?)?.toInt() ?? 0;
      final starts = DateTime.tryParse('${reveal['startsAt']}')?.toLocal() ??
          DateTime.now().add(Duration(milliseconds: ms));
      if (!mounted) return;
      setState(() {
        _reveal = reveal;
        _startsAt = starts;
        _remaining = _compute();
        _loading = false;
      });
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        final next = _compute();
        if (next == _remaining) return;
        setState(() => _remaining = next);
      });
    } on TimeoutException {
      _fail('The request timed out. Check your connection and try again.');
    } catch (err) {
      _fail(
        err
            .toString()
            .replaceFirst(RegExp(r'^(Exception|Bad state):\s*'), '')
            .trim(),
      );
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = message.isEmpty ? 'Something went wrong.' : message;
    });
  }

  Duration _compute() {
    final s = _startsAt;
    if (s == null) return Duration.zero;
    final d = s.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  // ── Derived ───────────────────────────────────────────────────────────

  String? get _tableId => (_reveal?['tableId'] as String?) ?? widget.tableId;

  bool get _revealed => _reveal?['revealed'] == true;

  List<({String name, String detail})> get _mates {
    final raw = _reveal?['mates'];
    if (raw is! List) return const [];
    final out = <({String name, String detail})>[];
    for (final e in raw) {
      if (e is! Map || e['label'] is! String) continue;
      final parts = (e['label'] as String).split(' · ');
      out.add((
        name: parts.first.trim(),
        detail: parts.length > 1 ? parts.sublist(1).join(' · ').trim() : '',
      ));
    }
    return out;
  }

  Map<String, dynamic>? get _menu {
    final m = _reveal?['menu'];
    return m is Map<String, dynamic> ? m : null;
  }

  Map<String, dynamic>? get _venue {
    final v = _reveal?['venue'];
    return v is Map<String, dynamic> ? v : null;
  }

  String get _venueTitle => (_venue?['name'] as String?) ?? widget.venueName;

  String get _venueSub {
    final v = _venue;
    if (v == null) return '';
    return [v['area'], v['city']]
        .whereType<String>()
        .where((s) => s.trim().isNotEmpty)
        .join(', ');
  }

  String get _statusLabel => switch (_reveal?['bookingStatus']) {
        'PENDING_PAYMENT' => 'Awaiting payment',
        'ATTENDED' => 'Checked in',
        'CANCELLED' => 'Cancelled',
        'NO_SHOW' => 'No show',
        _ => 'Confirmed',
      };

  bool get _canChat {
    final status = _reveal?['bookingStatus'];
    final id = _tableId;
    return id != null &&
        id.isNotEmpty &&
        (status == null || status == 'CONFIRMED' || status == 'ATTENDED');
  }

  String get _unlockLabel {
    final at = DateTime.tryParse('${_reveal?['revealOpensAt']}')?.toLocal();
    if (at == null) return 'First names unlock 24 hours before dinner.';
    final time = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(at));
    return 'First names unlock ${NytoFormat.dayDate(at)} at $time.';
  }

  void _openChat() {
    final id = _tableId;
    if (id == null || id.isEmpty) return;
    final s = _startsAt;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TableChatScreen(
          tableId: id,
          venueName: _venueTitle,
          dayLabel: s == null ? '' : NytoFormat.dayDate(s),
          timeLabel: s == null
              ? ''
              : MaterialLocalizations.of(context)
                  .formatTimeOfDay(TimeOfDay.fromDateTime(s)),
        ),
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final showChat = !_loading && _error == null && _canChat;

    final Widget body;
    if (_loading) {
      body = const _RevealSkeleton(key: ValueKey('loading'));
    } else if (_error != null) {
      body = Center(
        key: const ValueKey('error'),
        child: NytoEmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Couldn’t load your table',
          message: _error!,
          actionLabel: 'Try again',
          onAction: _load,
        ),
      );
    } else {
      body = _content(context);
    }

    return Scaffold(
      backgroundColor: NytoColors.ground,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(
                NytoSpace.gutter - 2,
                NytoSpace.xxs,
                NytoSpace.gutter,
                0,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: NytoBackButton(),
              ),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: body,
              ),
            ),
            if (showChat)
              Container(
                padding: EdgeInsets.fromLTRB(
                  NytoSpace.gutter,
                  NytoSpace.sm,
                  NytoSpace.gutter,
                  NytoSpace.sm + (bottom > 0 ? bottom : NytoSpace.xs),
                ),
                decoration: const BoxDecoration(
                  color: NytoColors.surfaceElevated,
                  border: Border(top: BorderSide(color: NytoColors.border)),
                ),
                child: NytoButton(
                  label: 'Open table chat',
                  icon: Icons.chat_bubble_outline_rounded,
                  onPressed: _openChat,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    Widget reveal(int i, Widget child) =>
        reduceMotion ? child : NytoReveal(index: i, child: child);
    final mates = _mates;
    final menu = _menu;
    final courses = parseMenuCourses(
      menu?['courses'] is List
          ? (menu!['courses'] as List).whereType<String>().join('\n')
          : null,
    );
    final diet = dietaryLabel(menu?['dietaryType'] as String?);
    final address = (_venue?['address'] as String?)?.trim();

    return ListView(
      key: const ValueKey('content'),
      padding: const EdgeInsets.fromLTRB(
        NytoSpace.gutter,
        NytoSpace.md,
        NytoSpace.gutter,
        NytoSpace.xl,
      ),
      children: [
        reveal(
          0,
          NytoScreenTitle(
            eyebrow: 'Table reveal',
            title: _revealed ? 'Meet your table.' : 'Your table is coming together.',
            subtitle: _revealed
                ? 'The people joining you, by first name.'
                : _unlockLabel,
          ),
        ),
        const SizedBox(height: NytoSpace.xl),
        reveal(
          1,
          _CountdownHero(
            remaining: _remaining,
            venue: _venueTitle,
            venueSub: _venueSub,
            status: _statusLabel,
          ),
        ),
        const SizedBox(height: NytoSpace.section),
        reveal(
          2,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NytoSectionHeader(
                title: 'Tablemates',
                subtitle: _revealed && mates.isNotEmpty
                    ? '${mates.length} joining you'
                    : null,
              ),
              const SizedBox(height: NytoSpace.sm),
              if (!_revealed)
                _LockedNote(text: _unlockLabel)
              else if (mates.isEmpty)
                NytoCard(
                  padding: const EdgeInsets.all(NytoSpace.lg),
                  child: Row(
                    children: [
                      const NytoIconTile(
                        icon: Icons.event_seat_outlined,
                        accent: true,
                      ),
                      const SizedBox(width: NytoSpace.sm),
                      Expanded(
                        child: Text(
                          'You’re the first one here. Open seats can still '
                          'fill before the night.',
                          style: NytoText.callout,
                        ),
                      ),
                    ],
                  ),
                )
              else
                NytoCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: NytoSpace.md,
                    vertical: NytoSpace.xxs,
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < mates.length; i++) ...[
                        if (i > 0) const NytoDivider(indent: 52),
                        _MateRow(name: mates[i].name, detail: mates[i].detail),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: NytoSpace.section),
        reveal(
          3,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NytoSectionHeader(
                title: 'The menu',
                subtitle: (menu?['name'] as String?)?.trim(),
              ),
              const SizedBox(height: NytoSpace.sm),
              NytoCard(
                padding: const EdgeInsets.all(NytoSpace.lg),
                child: courses.isEmpty
                    ? Text(
                        'The kitchen hasn’t shared the courses yet. They’ll '
                        'appear here once it does.',
                        style: NytoText.callout,
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (diet != null) ...[
                            NytoTag(
                              diet.$1,
                              icon: diet.$2,
                              tone: NytoTagTone.accent,
                            ),
                            const SizedBox(height: NytoSpace.md),
                          ],
                          for (var i = 0; i < courses.length; i++) ...[
                            if (i > 0) const SizedBox(height: NytoSpace.md),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (courses[i].label.isNotEmpty) ...[
                                  Text(
                                    courses[i].label.toUpperCase(),
                                    style: NytoText.eyebrow.copyWith(
                                      color: NytoColors.cta,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                ],
                                Text(courses[i].dishes, style: NytoText.body),
                              ],
                            ),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
        if (address != null && address.isNotEmpty) ...[
          const SizedBox(height: NytoSpace.section),
          reveal(
            4,
            NytoCard(
              padding: const EdgeInsets.all(NytoSpace.md),
              child: NytoInfoRow(
                icon: Icons.place_outlined,
                label: 'Address',
                value: address,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Pieces
// ═══════════════════════════════════════════════════════════════════════════

class _CountdownHero extends StatelessWidget {
  const _CountdownHero({
    required this.remaining,
    required this.venue,
    required this.venueSub,
    required this.status,
  });

  final Duration remaining;
  final String venue;
  final String venueSub;
  final String status;

  String get _value {
    final r = remaining;
    if (r.inDays > 0) {
      return '${r.inDays}d ${r.inHours % 24}h ${r.inMinutes % 60}m';
    }
    final h = r.inHours.toString().padLeft(2, '0');
    final m = (r.inMinutes % 60).toString().padLeft(2, '0');
    final s = (r.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final started = remaining == Duration.zero;
    final white70 = Colors.white.withValues(alpha: 0.7);
    return Container(
      padding: const EdgeInsets.all(NytoSpace.lg),
      decoration: BoxDecoration(
        gradient: NytoGradients.cinematic,
        borderRadius: BorderRadius.circular(NytoRadius.hero),
        boxShadow: NytoShadow.hero,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                started ? 'UNDERWAY' : 'STARTS IN',
                style: NytoText.eyebrow.copyWith(color: white70),
              ),
              const Spacer(),
              NytoTag(
                status,
                tone: NytoTagTone.onDark,
                icon: Icons.check_rounded,
                dense: true,
              ),
            ],
          ),
          const SizedBox(height: NytoSpace.sm),
          Semantics(
            label: started ? 'The night has started' : 'Starts in $_value',
            excludeSemantics: true,
            child: Text(
              started ? 'Enjoy the night.' : _value,
              style: started
                  ? NytoText.title1.copyWith(color: Colors.white)
                  : NytoText.code.copyWith(
                      fontSize: 30,
                      letterSpacing: 1.5,
                      color: Colors.white,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
            ),
          ),
          const SizedBox(height: NytoSpace.lg),
          const NytoDivider(onDark: true),
          const SizedBox(height: NytoSpace.md),
          Text(venue, style: NytoText.title3.copyWith(color: Colors.white)),
          if (venueSub.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(venueSub, style: NytoText.footnote.copyWith(color: white70)),
          ],
        ],
      ),
    );
  }
}

class _MateRow extends StatelessWidget {
  const _MateRow({required this.name, required this.detail});

  final String name;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final initial = name.isEmpty ? '?' : name.characters.first.toUpperCase();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: NytoSpace.sm),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: NytoColors.ctaTint,
              shape: BoxShape.circle,
            ),
            child: Text(
              initial,
              style: NytoText.title3.copyWith(
                fontSize: 18,
                color: NytoColors.ctaDeep,
              ),
            ),
          ),
          const SizedBox(width: NytoSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: NytoText.bodyStrong),
                if (detail.isNotEmpty)
                  Text(detail, style: NytoText.caption),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LockedNote extends StatelessWidget {
  const _LockedNote({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return NytoCard(
      padding: const EdgeInsets.all(NytoSpace.lg),
      child: Row(
        children: [
          const NytoIconTile(icon: Icons.lock_clock_outlined),
          const SizedBox(width: NytoSpace.sm),
          Expanded(child: Text(text, style: NytoText.callout)),
        ],
      ),
    );
  }
}

class _RevealSkeleton extends StatelessWidget {
  const _RevealSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        NytoSpace.gutter,
        NytoSpace.md,
        NytoSpace.gutter,
        NytoSpace.xl,
      ),
      children: const [
        NytoSkeleton(width: 90, height: 11),
        SizedBox(height: NytoSpace.xs),
        NytoSkeleton(width: 240, height: 30),
        SizedBox(height: NytoSpace.xs),
        NytoSkeleton(width: 200, height: 14),
        SizedBox(height: NytoSpace.xl),
        NytoSkeleton(height: 190, radius: NytoRadius.hero),
        SizedBox(height: NytoSpace.section),
        NytoSkeleton(width: 120, height: 20),
        SizedBox(height: NytoSpace.sm),
        NytoSkeleton(height: 120, radius: NytoRadius.card),
        SizedBox(height: NytoSpace.section),
        NytoSkeleton(width: 100, height: 20),
        SizedBox(height: NytoSpace.sm),
        NytoSkeleton(height: 140, radius: NytoRadius.card),
      ],
    );
  }
}
