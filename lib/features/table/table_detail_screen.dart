import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/theme/app_theme.dart';
import 'package:nyto_app/core/widgets/nyto_glass.dart';
import 'package:nyto_app/domain/table.dart';
import 'package:nyto_app/features/booking/booking_opens_screen.dart';
import 'package:nyto_app/features/booking/booking_type_screen.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';
import 'package:nyto_app/features/table/table_menu_gallery.dart';

/// Full-screen table detail before booking (boss Home → Detail flow).
class TableDetailScreen extends StatefulWidget {
  const TableDetailScreen({super.key, required this.table});

  final UpcomingTable table;

  @override
  State<TableDetailScreen> createState() => _TableDetailScreenState();
}

class _TableDetailScreenState extends State<TableDetailScreen> {
  late UpcomingTable _table;
  bool _loading = true;
  bool _booking = false;

  @override
  void initState() {
    super.initState();
    _table = widget.table;
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final res = await tablesApi
          .getById(widget.table.id)
          .timeout(const Duration(seconds: 8));
      final raw = res['table'];
      if (raw is Map<String, dynamic> && mounted) {
        setState(() {
          _table = UpcomingTable.fromJson(raw);
          _loading = false;
        });
        return;
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _book() async {
    if (_booking) return;
    setState(() => _booking = true);
    try {
      if (!_table.bookable) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => BookingOpensScreen(table: _table),
          ),
        );
        return;
      }
      await Navigator.of(context).push(
        onboardingRoute(BookingTypeScreen(table: _table)),
      );
    } finally {
      if (mounted) setState(() => _booking = false);
    }
  }

  /// Meal / offer chip — prefer inclusion copy over generic payment label.
  String _offerChip(UpcomingTable t) {
    for (final item in t.inclusions) {
      final lower = item.toLowerCase();
      if (lower.contains('course') || lower.contains('dinner')) {
        return item;
      }
    }
    if (t.paymentType == TablePaymentType.allInclusive) {
      return '3-course dinner';
    }
    return t.paymentTypeLabel;
  }

  /// Customer-facing inclusions only — drop ops jargon, keep it short.
  List<String> _customerInclusions(UpcomingTable t) {
    final filtered = <String>[];
    for (final raw in t.inclusions) {
      final item = raw.trim();
      if (item.isEmpty) continue;
      final lower = item.toLowerCase();
      if (lower.contains('host facilitation') ||
          lower.contains('facilitation') ||
          lower == 'host') {
        continue;
      }
      filtered.add(item);
      if (filtered.length >= 2) break;
    }
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final t = _table;
    final inclusions = _customerInclusions(t);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final ctaReserve = 28.0 + 56.0 + 16.0 + bottomInset;

    return Scaffold(
      backgroundColor: NytoColors.brandInk,
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          const NytoAmbientField(intense: true),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 20, 0),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(
                          Icons.arrow_back_ios_new,
                          size: 18,
                          color: NytoColors.cream.withValues(alpha: 0.8),
                        ),
                      ),
                      const Spacer(),
                      if (_loading)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: NytoColors.cta,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(22, 8, 22, ctaReserve),
                  children: [
                    // ── Hero media (unboxed) ─────────────────────────────
                    TableMenuGallery(
                      tableId: t.id,
                      inclusions: t.inclusions,
                    ),

                    // ── Identity ─────────────────────────────────────────
                    const SizedBox(height: 24),
                    Text(
                      t.venueName ?? t.area,
                      style: GoogleFonts.dmSerifDisplay(
                        fontSize: 30,
                        height: 1.15,
                        color: NytoColors.cream,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          size: 16,
                          color: NytoColors.ctaSoft.withValues(alpha: 0.9),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            '${t.area} · ${t.city}',
                            style: GoogleFonts.dmSans(
                              fontSize: 14,
                              color: NytoColors.cream.withValues(alpha: 0.55),
                            ),
                          ),
                        ),
                      ],
                    ),

                    // ── Quick Facts Strip (Airbnb / Zomato District style) ──
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: NytoColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: NytoColors.border),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _FactCell(
                              icon: Icons.calendar_today_rounded,
                              label: 'DATE',
                              value: '${t.weekday}, ${t.dateLabel}',
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 30,
                            color: NytoColors.border,
                          ),
                          Expanded(
                            child: _FactCell(
                              icon: Icons.schedule_rounded,
                              label: 'TIME',
                              value: t.timeLabel,
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 30,
                            color: NytoColors.border,
                          ),
                          Expanded(
                            child: _FactCell(
                              icon: Icons.restaurant_rounded,
                              label: 'FORMAT',
                              value: t.tableTypeLabel,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // ── Your Table of 6 Seat Preview ─────────────────────
                    const SizedBox(height: 14),
                    _SeatPreviewCard(
                      capacity: t.capacity,
                      seatsTaken: t.seatsTaken,
                      availability: t.seatMixLabel,
                      offer: _offerChip(t),
                    ),

                    // ── Editorial vibe ───────────────────────────────────
                    if (t.vibeCopy != null &&
                        t.vibeCopy!.trim().isNotEmpty) ...[
                      const SizedBox(height: 28),
                      Text(
                        t.vibeCopy!,
                        style: GoogleFonts.dmSans(
                          fontSize: 16,
                          height: 1.5,
                          fontWeight: FontWeight.w400,
                          color: NytoColors.cream.withValues(alpha: 0.78),
                        ),
                      ),
                    ],

                    // ── What's included (LEVEL 0 — typography only) ──────
                    if (inclusions.isNotEmpty) ...[
                      const SizedBox(height: 28),
                      _SectionRule(),
                      const SizedBox(height: 20),
                      Text(
                        "WHAT'S INCLUDED",
                        style: GoogleFonts.dmSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.2,
                          color: NytoColors.cream.withValues(alpha: 0.4),
                        ),
                      ),
                      const SizedBox(height: 14),
                      for (final item in inclusions)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 1),
                                child: Icon(
                                  Icons.check_rounded,
                                  size: 16,
                                  color: NytoColors.ctaSoft
                                      .withValues(alpha: 0.85),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  item,
                                  style: GoogleFonts.dmSans(
                                    fontSize: 14,
                                    height: 1.4,
                                    color: NytoColors.cream
                                        .withValues(alpha: 0.78),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],

                    // ── Matching (quiet differentiator) ──────────────────
                    const SizedBox(height: 28),
                    _SectionRule(),
                    const SizedBox(height: 20),
                    const _MatchingBlock(),
                  ],
                ),
              ),
            ],
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _BookCtaBar(
              priceLabel: '₹${t.priceInr}',
              priceSub: t.paymentType == TablePaymentType.payOwnBill
                  ? 'Connection fee'
                  : 'per seat · all-in',
              label: t.bookable ? 'Book this table' : 'Opens soon',
              onPressed: _booking ? null : _book,
              bottomInset: bottomInset,
            ),
          ),
        ],
      ),
    );
  }
}

class _FactCell extends StatelessWidget {
  const _FactCell({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: NytoColors.cta),
        const SizedBox(height: 5),
        Text(
          label,
          style: GoogleFonts.dmSans(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.0,
            color: NytoColors.muted,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.dmSans(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: NytoColors.headline,
          ),
        ),
      ],
    );
  }
}

class _SeatPreviewCard extends StatelessWidget {
  const _SeatPreviewCard({
    required this.capacity,
    required this.seatsTaken,
    required this.availability,
    required this.offer,
  });

  final int capacity;
  final int seatsTaken;
  final String availability;
  final String offer;

  @override
  Widget build(BuildContext context) {
    final total = capacity.clamp(2, 8);
    final taken = seatsTaken.clamp(0, total);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: NytoColors.surfaceElevated,
        border: Border.all(color: NytoColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Table of $total · $offer',
                style: GoogleFonts.dmSans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: NytoColors.headline,
                ),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: NytoColors.mossSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  availability,
                  style: GoogleFonts.dmSans(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: NytoColors.moss,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (int i = 0; i < total; i++)
                Expanded(
                  child: Container(
                    height: 36,
                    margin: EdgeInsets.only(right: i == total - 1 ? 0 : 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: i < taken
                          ? NytoColors.primaryCta
                          : NytoColors.ctaTint,
                      border: Border.all(
                        color: i < taken
                            ? NytoColors.primaryCta
                            : NytoColors.cta.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Icon(
                      i < taken ? Icons.person_rounded : Icons.add_rounded,
                      size: 17,
                      color: i < taken ? Colors.white : NytoColors.cta,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionRule extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,
      color: NytoColors.border,
    );
  }
}

class _MatchingBlock extends StatelessWidget {
  const _MatchingBlock();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'MATCHED BY',
          style: GoogleFonts.dmSans(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.2,
            color: NytoColors.cream.withValues(alpha: 0.4),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Age · interests · personality',
          style: GoogleFonts.dmSans(
            fontSize: 15,
            height: 1.4,
            color: NytoColors.cream.withValues(alpha: 0.72),
          ),
        ),
      ],
    );
  }
}

/// Sticky Airbnb / Zomato checkout bar with price + primary CTA.
class _BookCtaBar extends StatelessWidget {
  const _BookCtaBar({
    required this.priceLabel,
    required this.priceSub,
    required this.label,
    required this.onPressed,
    required this.bottomInset,
  });

  final String priceLabel;
  final String priceSub;
  final String label;
  final VoidCallback? onPressed;
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;

    return Container(
      padding: EdgeInsets.fromLTRB(22, 14, 22, 14 + bottomInset),
      decoration: BoxDecoration(
        color: NytoColors.surfaceElevated,
        border: const Border(
          top: BorderSide(color: NytoColors.border),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                priceLabel,
                style: GoogleFonts.dmSerifDisplay(
                  fontSize: 25,
                  height: 1.05,
                  color: NytoColors.headline,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                priceSub,
                style: GoogleFonts.dmSans(
                  fontSize: 12,
                  color: NytoColors.subtext,
                ),
              ),
            ],
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onPressed,
                borderRadius: BorderRadius.circular(28),
                splashColor: Colors.white24,
                highlightColor: Colors.white10,
                child: Ink(
                  height: 54,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    color: enabled
                        ? NytoColors.primaryCta
                        : NytoColors.surfaceSoft,
                    border: enabled
                        ? null
                        : Border.all(color: NytoColors.border),
                  ),
                  child: Center(
                    child: Text(
                      label,
                      style: GoogleFonts.dmSans(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: enabled
                            ? NytoColors.onPrimaryCta
                            : NytoColors.muted,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: NytoColors.cta.withValues(alpha: 0.1),
        border: Border.all(
          color: NytoColors.ctaSoft.withValues(alpha: 0.28),
        ),
      ),
      child: Text(
        label,
        style: GoogleFonts.dmSans(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: NytoColors.ctaSoft.withValues(alpha: 0.92),
        ),
      ),
    );
  }
}
