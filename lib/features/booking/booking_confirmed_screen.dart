import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/domain/table.dart';
import 'package:nyto_app/features/home/home_screen.dart';
import 'package:nyto_app/features/table/table_chat_screen.dart';

/// Success moment after payment: pulse-ring check, one medium haptic,
/// "You're in.", a Where / When / Paid summary and the entry code.
class BookingConfirmedScreen extends StatefulWidget {
  const BookingConfirmedScreen({
    super.key,
    required this.table,
    required this.bookingId,
    required this.amountPaid,
    this.checkInCode,
  });

  final UpcomingTable table;
  final String bookingId;
  final int amountPaid;
  final String? checkInCode;

  @override
  State<BookingConfirmedScreen> createState() => _BookingConfirmedScreenState();
}

class _BookingConfirmedScreenState extends State<BookingConfirmedScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    HapticFeedback.mediumImpact();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _ctrl.value = 1;
    } else {
      _ctrl.forward();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Animation<double> _interval(double a, double b) => CurvedAnimation(
        parent: _ctrl,
        curve: Interval(a, b, curve: Curves.easeOutCubic),
      );

  Widget _stagger(double start, Widget child) {
    final anim = _interval(start, (start + 0.35).clamp(0.0, 1.0));
    return AnimatedBuilder(
      animation: anim,
      child: child,
      builder: (context, child) => Opacity(
        opacity: anim.value,
        child: Transform.translate(
          offset: Offset(0, (1 - anim.value) * 14),
          child: child,
        ),
      ),
    );
  }

  String get _dayLong {
    const map = {
      'Mon': 'Monday',
      'Tue': 'Tuesday',
      'Wed': 'Wednesday',
      'Thu': 'Thursday',
      'Fri': 'Friday',
      'Sat': 'Saturday',
      'Sun': 'Sunday',
    };
    return map[widget.table.weekday] ?? widget.table.weekday;
  }

  void _done() {
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.popUntil((route) => route.isFirst);
    } else {
      nav.pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const HomeScreen()),
      );
    }
  }

  void _goBookings() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const HomeScreen(initialTab: 2)),
      (_) => false,
    );
  }

  void _openChat() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TableChatScreen(
          tableId: widget.table.id,
          venueName: widget.table.venueName ?? widget.table.area,
          dayLabel: _dayLong,
          timeLabel: widget.table.timeLabel,
        ),
      ),
    );
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) showNytoToast(context, 'Entry code copied');
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.table;
    final venue =
        (t.venueName?.trim().isNotEmpty ?? false) ? t.venueName! : t.area;
    final where = NytoFormat.venueArea(venue, t.area).replaceAll(' · ', ', ');
    final code = widget.checkInCode?.trim();
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: NytoColors.ground,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  NytoSpace.gutter,
                  NytoSpace.section + NytoSpace.md,
                  NytoSpace.gutter,
                  NytoSpace.xl,
                ),
                children: [
                  Center(child: _PulseCheck(animation: _ctrl)),
                  const SizedBox(height: NytoSpace.xl),
                  _stagger(
                    0.2,
                    Semantics(
                      header: true,
                      liveRegion: true,
                      child: Text(
                        'You’re in.',
                        textAlign: TextAlign.center,
                        style: NytoText.display.copyWith(fontSize: 44),
                      ),
                    ),
                  ),
                  const SizedBox(height: NytoSpace.xs),
                  _stagger(
                    0.26,
                    Text(
                      'Your seat is confirmed. See you at the table.',
                      textAlign: TextAlign.center,
                      style: NytoText.callout.copyWith(fontSize: 15),
                    ),
                  ),
                  const SizedBox(height: NytoSpace.xl),
                  _stagger(
                    0.34,
                    NytoCard(
                      padding: const EdgeInsets.all(NytoSpace.md),
                      child: Column(
                        children: [
                          NytoInfoRow(
                            icon: Icons.place_outlined,
                            label: 'Where',
                            value: where,
                          ),
                          const SizedBox(height: NytoSpace.sm),
                          const NytoDivider(indent: 50),
                          const SizedBox(height: NytoSpace.sm),
                          NytoInfoRow(
                            icon: Icons.event_rounded,
                            label: 'When',
                            value: '${t.fullDateLabel} · '
                                '${NytoFormat.time(t.timeLabel)}',
                          ),
                          const SizedBox(height: NytoSpace.sm),
                          const NytoDivider(indent: 50),
                          const SizedBox(height: NytoSpace.sm),
                          NytoInfoRow(
                            icon: Icons.check_circle_outline_rounded,
                            label: 'Paid',
                            value: '${NytoFormat.inr(widget.amountPaid)} · '
                                'incl. GST',
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (code != null && code.isNotEmpty) ...[
                    const SizedBox(height: NytoSpace.sm),
                    _stagger(
                      0.42,
                      _EntryTicket(code: code, onCopy: () => _copyCode(code)),
                    ),
                  ],
                  const SizedBox(height: NytoSpace.lg),
                  _stagger(
                    0.48,
                    const Column(
                      children: [
                        _NextLine(
                          icon: Icons.lock_clock_outlined,
                          text: 'Tablemates’ first names unlock 24 hours '
                              'before.',
                        ),
                        SizedBox(height: NytoSpace.sm),
                        _NextLine(
                          icon: Icons.chat_bubble_outline_rounded,
                          text: 'The table chat is open — say hello whenever '
                              'you like.',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                NytoSpace.gutter,
                NytoSpace.xs,
                NytoSpace.gutter,
                NytoSpace.xs + (bottom > 0 ? bottom : NytoSpace.sm),
              ),
              child: _stagger(
                0.55,
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    NytoButton(label: 'Done', onPressed: _done),
                    const SizedBox(height: NytoSpace.xs),
                    NytoButton.secondary(
                      label: 'Open table chat',
                      icon: Icons.chat_bubble_outline_rounded,
                      onPressed: _openChat,
                    ),
                    const SizedBox(height: NytoSpace.xxs),
                    Center(
                      child: NytoButton.text(
                        label: 'Go to my bookings',
                        onPressed: _goBookings,
                      ),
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

/// Green check with two rings that pulse out once and fade. Not looping.
class _PulseCheck extends StatelessWidget {
  const _PulseCheck({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    final badge = CurvedAnimation(
      parent: animation,
      curve: const Interval(0, 0.35, curve: Curves.easeOutCubic),
    );
    final ring1 = CurvedAnimation(
      parent: animation,
      curve: const Interval(0.12, 0.8, curve: Curves.easeOutCubic),
    );
    final ring2 = CurvedAnimation(
      parent: animation,
      curve: const Interval(0.32, 1, curve: Curves.easeOutCubic),
    );

    Widget ring(Animation<double> a) => AnimatedBuilder(
          animation: a,
          builder: (_, __) {
            final v = a.value;
            final done = animation.isCompleted || v >= 1;
            return Opacity(
              opacity: done ? 0 : (1 - v) * 0.5,
              child: Container(
                width: 88 + 64 * v,
                height: 88 + 64 * v,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: NytoColors.cta, width: 1.5),
                ),
              ),
            );
          },
        );

    return Semantics(
      label: 'Booking confirmed',
      child: SizedBox(
        width: 152,
        height: 152,
        child: Stack(
          alignment: Alignment.center,
          children: [
            ring(ring1),
            ring(ring2),
            AnimatedBuilder(
              animation: badge,
              builder: (_, child) => Opacity(
                opacity: badge.value,
                child: Transform.scale(
                  scale: 0.85 + 0.15 * badge.value,
                  child: child,
                ),
              ),
              child: Container(
                width: 88,
                height: 88,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: NytoGradients.bubble,
                  boxShadow: NytoShadow.hero,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  size: 46,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact venue-entry ticket — the one dark surface on this screen.
class _EntryTicket extends StatelessWidget {
  const _EntryTicket({required this.code, required this.onCopy});

  final String code;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final white70 = Colors.white.withValues(alpha: 0.7);
    return Container(
      padding: const EdgeInsets.fromLTRB(
        NytoSpace.lg,
        NytoSpace.md,
        NytoSpace.xs,
        NytoSpace.md,
      ),
      decoration: BoxDecoration(
        gradient: NytoGradients.ticket,
        borderRadius: BorderRadius.circular(NytoRadius.card),
        boxShadow: NytoShadow.hero,
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              label: 'Venue entry code ${code.split('').join(' ')}',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'VENUE ENTRY',
                    style: NytoText.eyebrow.copyWith(color: white70),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    code,
                    style: NytoText.code.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Show this at the door.',
                    style: NytoText.caption.copyWith(color: white70),
                  ),
                ],
              ),
            ),
          ),
          NytoIconButton(
            icon: Icons.copy_rounded,
            tooltip: 'Copy entry code',
            onDark: true,
            onPressed: onCopy,
          ),
        ],
      ),
    );
  }
}

class _NextLine extends StatelessWidget {
  const _NextLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: NytoColors.subtext),
        const SizedBox(width: NytoSpace.sm),
        Expanded(child: Text(text, style: NytoText.footnote)),
      ],
    );
  }
}
