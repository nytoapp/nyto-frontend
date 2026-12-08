import 'dart:async';

import 'package:flutter/material.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/domain/table.dart';
import 'package:nyto_app/features/booking/payment_screen.dart';
import 'package:nyto_app/features/booking/table_profile_screen.dart';
import 'package:nyto_app/features/home/home_screen.dart';
import 'package:nyto_app/features/verification/verify_identity_hub_screen.dart';

/// Seat picker — how many seats, under the table type's rules:
/// Weekly / Women-Led: solo (1) or group (2–3). Couples: one couple, exactly
/// 2 seats. Singles: solo, 1 seat. The server re-checks every rule; its
/// refusals are shown verbatim.
class BookingTypeScreen extends StatefulWidget {
  const BookingTypeScreen({super.key, required this.table});

  final UpcomingTable table;

  @override
  State<BookingTypeScreen> createState() => _BookingTypeScreenState();
}

class _SeatOption {
  const _SeatOption({
    required this.type,
    required this.seats,
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String type;
  final int seats;
  final String title;
  final String subtitle;
  final IconData icon;
}

/// A seat hold created on this screen (PENDING_PAYMENT, 20 minutes).
class _Hold {
  const _Hold({
    required this.id,
    required this.type,
    required this.seats,
    required this.subtotal,
    required this.gst,
    required this.total,
    required this.expiresAt,
  });

  final String id;
  final String type;
  final int seats;
  final int subtotal;
  final int gst;
  final int total;
  final DateTime expiresAt;

  bool get expired => !DateTime.now().isBefore(expiresAt);
}

const _gstRate = 0.05;
const _holdFallback = Duration(minutes: 20);

class _BookingTypeScreenState extends State<BookingTypeScreen> {
  late final List<_SeatOption> _options;
  late _SeatOption _selected;
  bool _loading = false;
  String? _error;
  _Hold? _hold;

  UpcomingTable get t => widget.table;

  @override
  void initState() {
    super.initState();
    _options = switch (t.tableType) {
      NytoTableType.couples => const [
          _SeatOption(
            type: 'COUPLE',
            seats: 2,
            title: 'As a couple',
            subtitle: 'Two seats, one booking for you both',
            icon: Icons.wine_bar_rounded,
          ),
        ],
      NytoTableType.singles => const [
          _SeatOption(
            type: 'SOLO',
            seats: 1,
            title: 'Solo seat',
            subtitle: 'Singles tables are one seat per guest',
            icon: Icons.person_rounded,
          ),
        ],
      _ => const [
          _SeatOption(
            type: 'SOLO',
            seats: 1,
            title: 'Solo',
            subtitle: 'One seat. We match you into the table.',
            icon: Icons.person_rounded,
          ),
          _SeatOption(
            type: 'GROUP',
            seats: 2,
            title: 'Group of 2',
            subtitle: 'You and a friend, seated together',
            icon: Icons.people_rounded,
          ),
          _SeatOption(
            type: 'GROUP',
            seats: 3,
            title: 'Group of 3',
            subtitle: 'Three of you, seated together',
            icon: Icons.groups_rounded,
          ),
        ],
    };
    _selected = _options.firstWhere(
      (o) => o.seats <= t.seatsLeft,
      orElse: () => _options.first,
    );
  }

  bool _available(_SeatOption o) => o.seats <= t.seatsLeft;

  int get _subtotal => t.priceInr * _selected.seats;
  int get _gst => (_subtotal * _gstRate).round();
  int get _total => _subtotal + _gst;

  String get _title => switch (t.tableType) {
        NytoTableType.couples => 'Book as a couple.',
        NytoTableType.singles => 'Your seat at the table.',
        _ => 'How many seats?',
      };

  String get _subtitle => switch (t.tableType) {
        NytoTableType.couples =>
          'Three couples share one long table. One booking covers you both.',
        NytoTableType.singles =>
          'Solo seats only, so every guest arrives on equal footing.',
        _ => 'Come solo or bring up to two friends. Everyone else is matched.',
      };

  // ── Flow ──────────────────────────────────────────────────────────────

  Future<void> _continue() async {
    if (_loading || !_available(_selected)) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    final verified = await openVerificationGate(
      context,
      reason: 'Verify before you reserve, so everyone at the table is real.',
    );
    if (!mounted) return;
    if (!verified) {
      setState(() => _loading = false);
      return;
    }

    if (!await _ensureTableProfile()) {
      if (!mounted) return;
      setState(() => _loading = false);
      return;
    }

    final hold = await _holdForSelection();
    if (!mounted) return;
    setState(() => _loading = false);
    if (hold == null) return;

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PaymentScreen(
          table: t,
          bookingId: hold.id,
          seatCount: hold.seats,
          seatSubtotal: hold.subtotal,
          gst: hold.gst,
          total: hold.total,
          holdExpiresAt: hold.expiresAt,
        ),
      ),
    );
  }

  Future<bool> _ensureTableProfile() async {
    try {
      final me = await authApi.me().timeout(const Duration(seconds: 8));
      final raw = me['user'];
      final user = raw is Map ? raw.cast<String, dynamic>() : null;
      if (tableProfileComplete(user, t.tableType)) return true;
    } catch (_) {
      // Still ask — matching needs these answers.
    }
    if (!mounted) return false;

    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => TableProfileScreen(table: t),
      ),
    );
    return saved == true;
  }

  /// Reuses the hold this screen already made when the guest comes back
  /// with the same choice; releases it first if they changed their mind.
  /// (Creating a second booking would be refused as a duplicate.)
  Future<_Hold?> _holdForSelection() async {
    final existing = _hold;
    if (existing != null) {
      final same = existing.type == _selected.type &&
          existing.seats == _selected.seats;
      if (same && !existing.expired) return existing;
      try {
        await bookingsApi.cancel(existing.id).timeout(
              const Duration(seconds: 8),
            );
      } catch (err) {
        if (!existing.expired) {
          _showError(_errorText(err));
          return null;
        }
      }
      _hold = null;
    }

    try {
      final res = await bookingsApi
          .create(
            tableId: t.id,
            bookingType: _selected.type,
            seatsBooked: _selected.seats,
          )
          .timeout(const Duration(seconds: 10));
      final booking = res['booking'] as Map<String, dynamic>?;
      final pricing = res['pricing'] as Map<String, dynamic>?;
      final id = booking?['id'];
      if (id is! String || id.isEmpty) {
        throw StateError('The booking was created without an id.');
      }
      final ttlMs = (res['holdExpiresInMs'] as num?)?.toInt();
      final ttl = ttlMs == null ? _holdFallback : Duration(milliseconds: ttlMs);
      final created =
          DateTime.tryParse('${booking?['createdAt']}')?.toLocal() ??
              DateTime.now();
      final hold = _Hold(
        id: id,
        type: _selected.type,
        seats: _selected.seats,
        subtotal: (pricing?['seatSubtotal'] as num?)?.toInt() ?? _subtotal,
        gst: (pricing?['gst'] as num?)?.toInt() ?? _gst,
        total: (pricing?['total'] as num?)?.toInt() ?? _total,
        expiresAt: created.add(ttl),
      );
      _hold = hold;
      return hold;
    } on TimeoutException {
      _showError('The request timed out. Check your connection and try again.');
    } catch (err) {
      // An unpaid hold left over from an earlier visit: let it go and hold
      // the seats chosen now, instead of blocking the guest.
      if (!_retriedStale &&
          _errorText(err).toLowerCase().contains('pending booking') &&
          await _releaseStaleHold()) {
        _retriedStale = true;
        return _holdForSelection();
      }
      _showError(_errorText(err));
    }
    return null;
  }

  bool _retriedStale = false;

  Future<bool> _releaseStaleHold() async {
    try {
      final mine = await bookingsApi.listMine();
      final stale = mine.where(
        (b) => b['tableId'] == t.id && b['status'] == 'PENDING_PAYMENT',
      );
      if (stale.isEmpty) return false;
      for (final b in stale) {
        await bookingsApi.cancel('${b['id']}');
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() => _error = message.isEmpty ? 'Something went wrong.' : message);
  }

  bool get _isDuplicateHold =>
      (_error ?? '').toLowerCase().contains('pending booking');

  void _openBookings() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const HomeScreen(initialTab: 2)),
      (_) => false,
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    Widget reveal(int i, Widget child) =>
        reduceMotion ? child : NytoReveal(index: i, child: child);
    final venue =
        (t.venueName?.trim().isNotEmpty ?? false) ? t.venueName! : t.area;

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
                      eyebrow: '${t.tableTypeLabel} · '
                          '${t.weekday} ${t.dateLabel}',
                      title: _title,
                      subtitle: _subtitle,
                    ),
                  ),
                  const SizedBox(height: NytoSpace.lg),
                  reveal(
                    1,
                    NytoCard(
                      flat: true,
                      padding: const EdgeInsets.symmetric(
                        horizontal: NytoSpace.md,
                        vertical: NytoSpace.sm,
                      ),
                      child: NytoInfoRow(
                        icon: Icons.event_rounded,
                        label: NytoFormat.venueArea(venue, t.area),
                        value: '${t.fullDateLabel} · '
                            '${NytoFormat.time(t.timeLabel)}',
                      ),
                    ),
                  ),
                  const SizedBox(height: NytoSpace.xl),
                  for (var i = 0; i < _options.length; i++) ...[
                    if (i > 0) const SizedBox(height: NytoSpace.sm),
                    reveal(
                      2 + i,
                      _OptionCard(
                        option: _options[i],
                        priceInr: t.priceInr,
                        selected: identical(_options[i], _selected),
                        available: _available(_options[i]),
                        seatsLeft: t.seatsLeft,
                        single: _options.length == 1,
                        onTap: () => setState(() {
                          _selected = _options[i];
                          _error = null;
                        }),
                      ),
                    ),
                  ],
                  const SizedBox(height: NytoSpace.lg),
                  reveal(5, _RuleNote(table: t)),
                  const SizedBox(height: NytoSpace.xl),
                  reveal(
                    6,
                    const Column(
                      children: [
                        _TrustLine(
                          icon: Icons.auto_awesome_outlined,
                          text: 'Matched by age, interests and personality',
                        ),
                        SizedBox(height: NytoSpace.sm),
                        _TrustLine(
                          icon: Icons.verified_user_outlined,
                          text: 'Every guest is identity-verified',
                        ),
                        SizedBox(height: NytoSpace.sm),
                        _TrustLine(
                          icon: Icons.undo_rounded,
                          text: 'Cancel before the night for a refund',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            _CheckoutBar(
              error: _error,
              errorAction: _isDuplicateHold ? _openBookings : null,
              onDismissError: () => setState(() => _error = null),
              total: _total,
              breakdown: '${NytoFormat.inr(t.priceInr)} × ${_selected.seats}'
                  ' + ${NytoFormat.inr(_gst)} GST',
              buttonLabel: _available(_selected) ? 'Continue' : 'No seats left',
              loading: _loading,
              onPressed: _available(_selected) ? _continue : null,
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Pieces
// ═══════════════════════════════════════════════════════════════════════════

class _OptionCard extends StatelessWidget {
  const _OptionCard({
    required this.option,
    required this.priceInr,
    required this.selected,
    required this.available,
    required this.seatsLeft,
    required this.single,
    required this.onTap,
  });

  final _SeatOption option;
  final int priceInr;
  final bool selected;
  final bool available;
  final int seatsLeft;

  /// Only one valid choice for this table type — shown as a fixed summary.
  final bool single;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = available
        ? option.subtitle
        : seatsLeft <= 0
            ? 'No seats left'
            : 'Only $seatsLeft ${seatsLeft == 1 ? 'seat' : 'seats'} left';
    final price = NytoFormat.inr(priceInr * option.seats);

    final card = NytoCard(
      selected: selected && available,
      onTap: available && !single ? onTap : null,
      padding: const EdgeInsets.fromLTRB(
        NytoSpace.md,
        NytoSpace.md,
        NytoSpace.md,
        NytoSpace.md,
      ),
      child: Opacity(
        opacity: available ? 1 : 0.55,
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: selected && available
                    ? NytoColors.cta
                    : NytoColors.surfaceSoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                option.icon,
                size: 21,
                color: selected && available
                    ? Colors.white
                    : NytoColors.headline,
              ),
            ),
            const SizedBox(width: NytoSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    option.title,
                    style: NytoText.headline.copyWith(
                      color: selected && available
                          ? NytoColors.ctaDeep
                          : NytoColors.headline,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: NytoText.footnote.copyWith(
                      color: available ? NytoColors.subtext : NytoColors.danger,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: NytoSpace.sm),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(price, style: NytoText.figure.copyWith(fontSize: 20)),
                const SizedBox(height: 6),
                NytoSeatDots(
                  capacity: option.seats,
                  taken: option.seats,
                  size: 7,
                ),
              ],
            ),
          ],
        ),
      ),
    );

    return Semantics(
      button: !single,
      selected: selected && available,
      enabled: available,
      label: '${option.title}. $subtitle. $price before GST.',
      excludeSemantics: true,
      child: card,
    );
  }
}

class _RuleNote extends StatelessWidget {
  const _RuleNote({required this.table});

  final UpcomingTable table;

  @override
  Widget build(BuildContext context) {
    final t = table;
    // The header already explains couples tables.
    if (t.tableType == NytoTableType.couples) return const SizedBox.shrink();
    final (IconData icon, String text) = switch (t.tableType) {
      NytoTableType.womenLed => (
          Icons.verified_user_outlined,
          'Women-led tables can only be booked by verified women.',
        ),
      NytoTableType.singles => (
          Icons.diversity_3_outlined,
          'This table welcomes all identities and orientations, with a '
              'balanced mix of up to 3 women and 3 men.',
        ),
      NytoTableType.couples => (
          Icons.wine_bar_outlined,
          'Couples tables seat exactly three couples. Book once for both '
              'of you.',
        ),
      NytoTableType.weekly => (
          Icons.groups_2_outlined,
          'Groups sit together. The rest of the table is matched around you.',
        ),
    };
    final hasMix = t.tableType == NytoTableType.singles &&
        (t.womenSeated > 0 || t.menSeated > 0);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NytoIconTile(icon: icon, size: 34, accent: true),
        const SizedBox(width: NytoSpace.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 2),
              Text(text, style: NytoText.callout),
              if (hasMix) ...[
                const SizedBox(height: 4),
                Text(
                  'So far: ${t.seatMixLabel}',
                  style: NytoText.label.copyWith(color: NytoColors.ctaDeep),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _TrustLine extends StatelessWidget {
  const _TrustLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: NytoColors.subtext),
        const SizedBox(width: NytoSpace.sm),
        Expanded(child: Text(text, style: NytoText.footnote)),
      ],
    );
  }
}

class _CheckoutBar extends StatelessWidget {
  const _CheckoutBar({
    required this.error,
    required this.errorAction,
    required this.onDismissError,
    required this.total,
    required this.breakdown,
    required this.buttonLabel,
    required this.loading,
    required this.onPressed,
  });

  final String? error;
  final VoidCallback? errorAction;
  final VoidCallback onDismissError;
  final int total;
  final String breakdown;
  final String buttonLabel;
  final bool loading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: error == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(bottom: NytoSpace.sm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        NytoErrorBanner(
                          title: 'We couldn’t hold your seat',
                          message: error!,
                          onDismiss: onDismissError,
                        ),
                        if (errorAction != null)
                          NytoButton.text(
                            label: 'Open my bookings',
                            trailingIcon: Icons.chevron_right_rounded,
                            onPressed: errorAction,
                          ),
                      ],
                    ),
                  ),
          ),
          Row(
            children: [
              Expanded(
                child: Semantics(
                  label: 'Total ${NytoFormat.inr(total)} including GST. '
                      '$breakdown.',
                  excludeSemantics: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        child: Text(
                          NytoFormat.inr(total),
                          key: ValueKey(total),
                          style: NytoText.figure,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        breakdown,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: NytoText.caption.copyWith(
                          color: NytoColors.subtext,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: NytoSpace.md),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 200),
                child: NytoButton(
                  label: buttonLabel,
                  expand: false,
                  loading: loading,
                  onPressed: onPressed,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// API messages pass through verbatim; Dart wrappers are stripped.
String _errorText(Object err) => err
    .toString()
    .replaceFirst(RegExp(r'^(Exception|Bad state):\s*'), '')
    .trim();
