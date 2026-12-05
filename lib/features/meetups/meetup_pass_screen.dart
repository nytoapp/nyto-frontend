import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/domain/meetup.dart';
import 'package:nyto_app/features/meetups/meetup_chat_screen.dart';

/// Wallet-grade meetup pass: entry code, when, where, and the group chat.
class MeetupPassScreen extends StatefulWidget {
  const MeetupPassScreen({
    super.key,
    required this.meetup,
    required this.registration,
    this.justBooked = false,
  });

  final Meetup meetup;
  final MeetupRegistration registration;

  /// Arrived straight from registering or paying — show the "You're in." moment.
  final bool justBooked;

  @override
  State<MeetupPassScreen> createState() => _MeetupPassScreenState();
}

class _MeetupPassScreenState extends State<MeetupPassScreen> {
  bool _copied = false;
  Timer? _copiedTimer;

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  Future<void> _copy(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    HapticFeedback.selectionClick();
    if (!mounted) return;
    setState(() => _copied = true);
    showNytoToast(context, 'Entry code copied');
    _copiedTimer?.cancel();
    _copiedTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  void _openChat() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MeetupChatScreen(meetup: widget.meetup),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.meetup;
    final reg = widget.registration;
    final active = reg.isConfirmed;
    final reduce = MediaQuery.disableAnimationsOf(context);

    Widget reveal(int i, Widget child) =>
        reduce ? child : NytoReveal(index: i, child: child);

    final title = widget.justBooked ? 'You’re in.' : 'Your pass';
    final subtitle = switch (reg.status) {
      'ATTENDED' => 'Checked in. The group chat stays open.',
      'CANCELLED' =>
        'This registration was cancelled. The entry code no longer works.',
      'NO_SHOW' => 'Marked as not attended.',
      'PENDING_PAYMENT' =>
        'Payment isn’t finished yet, so there’s no entry code.',
      _ =>
        widget.justBooked
            ? 'Show this pass at the door. The group chat is open — say hello.'
            : 'Show this pass at the door.',
    };

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: NytoColors.ground,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  NytoSpace.sm,
                  NytoSpace.xxs,
                  NytoSpace.gutter,
                  0,
                ),
                child: Row(
                  children: [
                    widget.justBooked
                        ? NytoIconButton(
                            icon: Icons.close_rounded,
                            tooltip: 'Close',
                            onPressed: () => Navigator.of(context).maybePop(),
                          )
                        : const NytoBackButton(),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    NytoSpace.gutter,
                    NytoSpace.md,
                    NytoSpace.gutter,
                    NytoSpace.xl,
                  ),
                  children: [
                    reveal(
                      0,
                      Semantics(
                        header: true,
                        child: Text(title, style: NytoText.title1),
                      ),
                    ),
                    const SizedBox(height: 6),
                    reveal(0, Text(subtitle, style: NytoText.callout)),
                    const SizedBox(height: NytoSpace.xl),
                    reveal(
                      1,
                      _PassCard(
                        meetup: m,
                        registration: reg,
                        copied: _copied,
                        onCopy: _copy,
                      ),
                    ),
                    const SizedBox(height: NytoSpace.xl),
                    if (active)
                      reveal(
                        2,
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(top: 1),
                              child: Icon(
                                Icons.info_outline_rounded,
                                size: 18,
                                color: NytoColors.muted,
                              ),
                            ),
                            const SizedBox(width: NytoSpace.sm),
                            Expanded(
                              child: Text(
                                m.isFree
                                    ? 'Can’t make it? Release your spot from the meetup page up to 3 hours before, so someone else can come.'
                                    : 'Tickets can’t be refunded in the app yet. If plans change, contact NYTO support from your profile.',
                                style: NytoText.footnote,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              if (active)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    NytoSpace.gutter,
                    NytoSpace.xs,
                    NytoSpace.gutter,
                    NytoSpace.md,
                  ),
                  child: NytoButton(
                    label: 'Open group chat',
                    icon: Icons.forum_outlined,
                    onPressed: _openChat,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

String _clock(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m ${d.hour < 12 ? 'AM' : 'PM'}';
}

class _PassCard extends StatelessWidget {
  const _PassCard({
    required this.meetup,
    required this.registration,
    required this.copied,
    required this.onCopy,
  });

  final Meetup meetup;
  final MeetupRegistration registration;
  final bool copied;
  final ValueChanged<String> onCopy;

  @override
  Widget build(BuildContext context) {
    final m = meetup;
    final reg = registration;
    final start = m.startsAt.toLocal();
    final end = m.endsAt?.toLocal();
    final code = reg.checkInCode?.trim() ?? '';
    final active = reg.isConfirmed;
    final exact = m.exactLocation?.trim() ?? '';
    final venue = m.venueName?.trim() ?? '';
    final place = exact.isNotEmpty ? exact : m.publicLocation;
    final paid = reg.amountPaid;
    final dim = Colors.white.withValues(alpha: 0.64);

    final statusTag = switch (reg.status) {
      'ATTENDED' => const NytoTag(
        'Checked in',
        tone: NytoTagTone.onDark,
        icon: Icons.check_rounded,
        dense: true,
      ),
      'CANCELLED' => const NytoTag(
        'Cancelled',
        tone: NytoTagTone.onDark,
        dense: true,
      ),
      'NO_SHOW' => const NytoTag(
        'Not attended',
        tone: NytoTagTone.onDark,
        dense: true,
      ),
      'PENDING_PAYMENT' => const NytoTag(
        'Payment pending',
        tone: NytoTagTone.onDark,
        dense: true,
      ),
      _ => const NytoTag('Meetup pass', tone: NytoTagTone.onDark, dense: true),
    };

    return Semantics(
      container: true,
      label:
          'Meetup pass for ${m.title}. '
          '${NytoFormat.dayDate(start)} at ${_clock(start)}. $place. '
          '${code.isNotEmpty && active ? 'Entry code ${code.split('').join(' ')}.' : ''}',
      child: Container(
        decoration: BoxDecoration(
          gradient: NytoGradients.ticket,
          borderRadius: BorderRadius.circular(NytoRadius.hero),
          boxShadow: NytoShadow.hero,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(NytoRadius.hero),
          child: Stack(
            children: [
              Positioned(
                top: -100,
                right: -80,
                child: IgnorePointer(
                  child: Container(
                    width: 260,
                    height: 260,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          NytoColors.ctaSoft.withValues(alpha: 0.28),
                          NytoColors.ctaSoft.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── Header ───────────────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 20, 18, 22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            ExcludeSemantics(
                              child: Text(
                                'NYTO',
                                style: NytoText.title3.copyWith(
                                  color: Colors.white,
                                  fontSize: 18,
                                  letterSpacing: 2.4,
                                ),
                              ),
                            ),
                            const Spacer(),
                            statusTag,
                          ],
                        ),
                        const SizedBox(height: NytoSpace.xl),
                        if ((m.groupName ?? '').isNotEmpty) ...[
                          Text(
                            m.groupName!.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: NytoText.eyebrow.copyWith(color: dim),
                          ),
                          const SizedBox(height: 6),
                        ],
                        Text(
                          m.title,
                          style: NytoText.title2.copyWith(color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                  const _Perforation(),
                  // ── Details grid ─────────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _Field(
                                label: 'Date',
                                value: NytoFormat.dayDate(start),
                              ),
                            ),
                            Expanded(
                              child: _Field(
                                label: 'Time',
                                value: end == null
                                    ? _clock(start)
                                    : '${_clock(start)} – ${_clock(end)}',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: NytoSpace.lg),
                        if (venue.isNotEmpty) ...[
                          _Field(label: 'Venue', value: venue),
                          const SizedBox(height: NytoSpace.lg),
                        ],
                        _Field(
                          label: exact.isNotEmpty ? 'Exact spot' : 'Where',
                          value: place.isNotEmpty ? place : 'Hyderabad',
                        ),
                        if (paid != null) ...[
                          const SizedBox(height: NytoSpace.lg),
                          _Field(
                            label: 'Ticket',
                            value: paid <= 0
                                ? 'Free'
                                : '${NytoFormat.inr(paid)} paid · incl. GST',
                          ),
                        ],
                      ],
                    ),
                  ),
                  const _Perforation(),
                  // ── Entry code ────────────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 20, 14, 22),
                    child: code.isEmpty || !active
                        ? Text(
                            reg.status == 'PENDING_PAYMENT'
                                ? 'Your entry code appears here once payment is confirmed.'
                                : 'No entry code for this registration.',
                            style: NytoText.callout.copyWith(color: dim),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'ENTRY CODE',
                                style: NytoText.eyebrow.copyWith(color: dim),
                              ),
                              const SizedBox(height: NytoSpace.xs),
                              Row(
                                children: [
                                  Expanded(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        code,
                                        maxLines: 1,
                                        style: NytoText.code.copyWith(
                                          fontSize: 40,
                                          letterSpacing: 8,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: NytoSpace.xs),
                                  NytoIconButton(
                                    icon: copied
                                        ? Icons.check_rounded
                                        : Icons.copy_rounded,
                                    tooltip: copied
                                        ? 'Copied'
                                        : 'Copy entry code',
                                    onDark: true,
                                    size: 46,
                                    onPressed: () => onCopy(code),
                                  ),
                                ],
                              ),
                              const SizedBox(height: NytoSpace.xs),
                              Text(
                                reg.status == 'ATTENDED'
                                    ? 'Used at the door.'
                                    : 'Staff check you in with this code.',
                                style: NytoText.caption.copyWith(color: dim),
                              ),
                            ],
                          ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: NytoText.eyebrow.copyWith(
            fontSize: 10,
            color: Colors.white.withValues(alpha: 0.64),
          ),
        ),
        const SizedBox(height: 5),
        Text(value, style: NytoText.bodyStrong.copyWith(color: Colors.white)),
      ],
    );
  }
}

/// Ticket tear line: two notches cut from the edges and a dashed rule.
class _Perforation extends StatelessWidget {
  const _Perforation();

  @override
  Widget build(BuildContext context) {
    const notch = 22.0;
    return SizedBox(
      height: notch,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            left: notch * 0.75,
            right: notch * 0.75,
            child: const CustomPaint(painter: _DashPainter()),
          ),
          const Positioned(
            left: -notch / 2,
            top: 0,
            child: _Notch(size: notch),
          ),
          const Positioned(
            right: -notch / 2,
            top: 0,
            child: _Notch(size: notch),
          ),
        ],
      ),
    );
  }
}

class _Notch extends StatelessWidget {
  const _Notch({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: NytoColors.ground,
        shape: BoxShape.circle,
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  const _DashPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.2)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    const dash = 6.0;
    const gap = 5.0;
    final y = size.height / 2;
    var x = 0.0;
    while (x < size.width) {
      canvas.drawLine(
        Offset(x, y),
        Offset((x + dash).clamp(0, size.width), y),
        paint,
      );
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter oldDelegate) => false;
}
