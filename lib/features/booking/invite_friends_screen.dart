import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/domain/table.dart';
import 'package:nyto_app/features/booking/payment_screen.dart';
import 'package:share_plus/share_plus.dart';

/// Optional step before payment: send friends a plain-text note about the
/// night. Same-table invite links are not built yet, so this never promises
/// one — it shares exactly the message shown on screen.
class InviteFriendsScreen extends StatefulWidget {
  const InviteFriendsScreen({
    super.key,
    required this.table,
    required this.bookingId,
    required this.seatCount,
    required this.seatSubtotal,
    required this.gst,
    required this.total,
    this.holdExpiresAt,
  });

  final UpcomingTable table;
  final String bookingId;
  final int seatCount;
  final int seatSubtotal;
  final int gst;
  final int total;

  /// When the PENDING_PAYMENT seat hold lapses, if known.
  final DateTime? holdExpiresAt;

  @override
  State<InviteFriendsScreen> createState() => _InviteFriendsScreenState();
}

class _InviteFriendsScreenState extends State<InviteFriendsScreen> {
  bool _sharing = false;
  bool _copied = false;
  bool _navigating = false;
  Timer? _copiedReset;

  UpcomingTable get t => widget.table;
  bool get _group => widget.seatCount > 1;

  String get _venue =>
      (t.venueName?.trim().isNotEmpty ?? false) ? t.venueName! : t.area;

  String get _place => NytoFormat.venueArea(_venue, t.area).replaceAll(' · ', ', ');

  String get _when => '${t.weekday} ${t.dateLabel}, ${NytoFormat.time(t.timeLabel)}';

  String get _message => _group
      ? 'I’m booking us ${widget.seatCount} seats at a NYTO dinner — $_when '
          'at $_place. We’ll sit together at a table of six.'
      : 'I’m going to a NYTO dinner — $_when at $_place. NYTO seats six '
          'people over one set menu. Book your own seat in the app if you’d '
          'like to try it.';

  @override
  void dispose() {
    _copiedReset?.cancel();
    super.dispose();
  }

  Future<void> _share() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      await SharePlus.instance.share(ShareParams(text: _message));
    } catch (err) {
      if (mounted) {
        showNytoToast(context, 'Couldn’t open sharing: $err', error: true);
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _message));
    if (!mounted) return;
    setState(() => _copied = true);
    showNytoToast(context, 'Message copied');
    _copiedReset?.cancel();
    _copiedReset = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  Future<void> _toPayment() async {
    if (_navigating) return;
    setState(() => _navigating = true);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PaymentScreen(
          table: t,
          seatCount: widget.seatCount,
          bookingId: widget.bookingId,
          seatSubtotal: widget.seatSubtotal,
          gst: widget.gst,
          total: widget.total,
          holdExpiresAt: widget.holdExpiresAt,
        ),
      ),
    );
    if (mounted) setState(() => _navigating = false);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    Widget reveal(int i, Widget child) =>
        reduceMotion ? child : NytoReveal(index: i, child: child);

    return Scaffold(
      backgroundColor: NytoColors.ground,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                NytoSpace.gutter - 2,
                NytoSpace.xxs,
                NytoSpace.gutter,
                0,
              ),
              child: Row(
                children: [
                  const NytoBackButton(),
                  const Spacer(),
                  if (widget.holdExpiresAt != null)
                    SeatHoldTimer(expiresAt: widget.holdExpiresAt!),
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
                    NytoScreenTitle(
                      eyebrow: 'Optional',
                      title: _group
                          ? 'Let your group know.'
                          : 'Know someone who’d love this?',
                      subtitle: _group
                          ? 'You’re holding ${widget.seatCount} seats '
                              'together. Send them the details.'
                          : 'Send them a note about the night. Same-table '
                              'invite links aren’t available yet.',
                    ),
                  ),
                  const SizedBox(height: NytoSpace.xl),
                  reveal(
                    1,
                    NytoCard(
                      padding: const EdgeInsets.all(NytoSpace.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.chat_bubble_outline_rounded,
                                size: 16,
                                color: NytoColors.muted,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'YOUR MESSAGE',
                                style: NytoText.eyebrow,
                              ),
                            ],
                          ),
                          const SizedBox(height: NytoSpace.sm),
                          Text(_message, style: NytoText.body),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: NytoSpace.md),
                  reveal(
                    2,
                    Row(
                      children: [
                        Expanded(
                          child: NytoButton.secondary(
                            label: 'Share',
                            icon: Icons.ios_share_rounded,
                            size: NytoButtonSize.medium,
                            loading: _sharing,
                            onPressed: _share,
                          ),
                        ),
                        const SizedBox(width: NytoSpace.sm),
                        Expanded(
                          child: NytoButton.secondary(
                            label: _copied ? 'Copied' : 'Copy',
                            icon: _copied
                                ? Icons.check_rounded
                                : Icons.copy_rounded,
                            size: NytoButtonSize.medium,
                            onPressed: _copy,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: NytoSpace.lg),
                  reveal(
                    3,
                    Text(
                      _group
                          ? 'Your seats are paid for in one go on the next '
                              'step. Friends don’t need to book separately.'
                          : 'You can skip this — it doesn’t change your '
                              'booking.',
                      style: NytoText.footnote,
                    ),
                  ),
                ],
              ),
            ),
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
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          NytoFormat.inr(widget.total),
                          style: NytoText.figure,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${widget.seatCount} '
                          '${widget.seatCount == 1 ? 'seat' : 'seats'} · '
                          'incl. GST',
                          style: NytoText.caption.copyWith(
                            color: NytoColors.subtext,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: NytoSpace.md),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: NytoButton(
                      label: 'Continue to pay',
                      expand: false,
                      loading: _navigating,
                      onPressed: _toPayment,
                    ),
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
