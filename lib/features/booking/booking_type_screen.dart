import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/theme/app_theme.dart';
import 'package:nyto_app/core/widgets/nyto_glass.dart';
import 'package:nyto_app/domain/table.dart';
import 'package:nyto_app/features/booking/invite_friends_screen.dart';
import 'package:nyto_app/features/booking/table_profile_screen.dart';
import 'package:nyto_app/features/verification/verify_identity_hub_screen.dart';

/// How are you booking? — options depend on table type.
class BookingTypeScreen extends StatefulWidget {
  const BookingTypeScreen({super.key, required this.table});

  final UpcomingTable table;

  @override
  State<BookingTypeScreen> createState() => _BookingTypeScreenState();
}

class _BookingTypeScreenState extends State<BookingTypeScreen> {
  bool _pressed = false;
  bool _loading = false;
  late String _bookingType;
  late int _seats;

  @override
  void initState() {
    super.initState();
    final t = widget.table.tableType;
    if (t == NytoTableType.couples) {
      _bookingType = 'COUPLE';
      _seats = 2;
    } else {
      _bookingType = 'SOLO';
      _seats = 1;
    }
  }

  bool get _allowsGroup =>
      widget.table.tableType == NytoTableType.weekly ||
      widget.table.tableType == NytoTableType.womenLed;

  String get _headline {
    switch (widget.table.tableType) {
      case NytoTableType.couples:
        return 'Book as a couple';
      case NytoTableType.singles:
        return 'Book your seat';
      default:
        return 'How are you booking?';
    }
  }

  String get _subtitle {
    switch (widget.table.tableType) {
      case NytoTableType.couples:
        return 'One booking covers both of you — 2 seats on a table of 3 couples.';
      case NytoTableType.singles:
        return 'Solo only. Live mix aims for 3 women · 3 men.';
      case NytoTableType.womenLed:
        return 'Women-Led table. Solo or a small group of 2–3.';
      case NytoTableType.weekly:
        return 'Solo or a small group of 2–3. Friends can also join later.';
    }
  }

  Future<void> _continue() async {
    if (_loading) return;
    setState(() {
      _pressed = false;
      _loading = true;
    });

    final verified = await openVerificationGate(
      context,
      reason: 'Verify before you reserve — so everyone at the table is real.',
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

    await _createBooking();
  }

  Future<bool> _ensureTableProfile() async {
    try {
      final me = await authApi.me().timeout(const Duration(seconds: 8));
      final raw = me['user'];
      final user = raw is Map ? raw.cast<String, dynamic>() : null;
      if (tableProfileComplete(user, widget.table.tableType)) return true;
    } catch (_) {
      // Still ask — matching needs these answers.
    }
    if (!mounted) return false;

    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => TableProfileScreen(table: widget.table),
      ),
    );
    return saved == true;
  }

  Future<void> _createBooking() async {
    const gstRate = 0.05;
    late String bookingId;
    final seatSubtotal = widget.table.priceInr * _seats;
    final gst = (seatSubtotal * gstRate).round();
    var total = seatSubtotal + gst;
    var sub = seatSubtotal;
    var gstAmt = gst;

    try {
      final res = await bookingsApi
          .create(
            tableId: widget.table.id,
            bookingType: _bookingType,
            seatsBooked: _seats,
          )
          .timeout(const Duration(seconds: 8));
      final booking = res['booking'] as Map<String, dynamic>?;
      final pricing = res['pricing'] as Map<String, dynamic>?;
      final id = booking?['id'];
      if (id is! String || id.isEmpty) {
        throw StateError('Missing booking id');
      }
      bookingId = id;
      if (pricing != null) {
        sub = pricing['seatSubtotal'] as int? ?? sub;
        gstAmt = pricing['gst'] as int? ?? gstAmt;
        total = pricing['total'] as int? ?? total;
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not create booking. Try again.'),
          backgroundColor: NytoColors.primaryCta,
        ),
      );
      return;
    }

    if (!mounted) return;
    setState(() => _loading = false);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => InviteFriendsScreen(
          table: widget.table,
          bookingId: bookingId,
          seatCount: _seats,
          seatSubtotal: sub,
          gst: gstAmt,
          total: total,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.table;
    return Scaffold(
      backgroundColor: NytoColors.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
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
                  Text(
                    'NYTO',
                    style: GoogleFonts.dmSerifDisplay(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: NytoColors.cta,
                      letterSpacing: 3.5,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(28, 20, 28, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _headline,
                      style: GoogleFonts.dmSerifDisplay(
                        fontSize: 30,
                        fontWeight: FontWeight.w400,
                        color: NytoColors.cream,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _subtitle,
                      style: GoogleFonts.dmSans(
                        fontSize: 14,
                        color: NytoColors.creamMuted,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 14),
                    // Context event summary strip
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: NytoColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: NytoColors.border),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: NytoColors.ctaTint,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: const Icon(
                              Icons.calendar_today_rounded,
                              size: 15,
                              color: NytoColors.cta,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${t.tableTypeLabel} · ${t.weekday} ${t.dateLabel} · ${t.timeLabel} · ${t.area}',
                              style: GoogleFonts.dmSans(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: NytoColors.headline,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (t.tableType == NytoTableType.singles) ...[
                      const SizedBox(height: 12),
                      Text(
                        t.seatMixLabel,
                        style: GoogleFonts.dmSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: NytoColors.cta,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    if (_allowsGroup) ...[
                      _OptionCard(
                        selected: _bookingType == 'SOLO',
                        icon: Icons.person_rounded,
                        badge: 'MOST POPULAR',
                        title: 'Solo',
                        subtitle: '1 seat · matched into a table of 6',
                        price: '₹${t.priceInr}',
                        onTap: () => setState(() {
                          _bookingType = 'SOLO';
                          _seats = 1;
                        }),
                      ),
                      const SizedBox(height: 11),
                      _OptionCard(
                        selected: _bookingType == 'GROUP' && _seats == 2,
                        icon: Icons.people_rounded,
                        title: 'Group of 2',
                        subtitle: '2 seats together · ₹${t.priceInr} each',
                        price: '₹${t.priceInr * 2}',
                        onTap: () => setState(() {
                          _bookingType = 'GROUP';
                          _seats = 2;
                        }),
                      ),
                      const SizedBox(height: 11),
                      _OptionCard(
                        selected: _bookingType == 'GROUP' && _seats == 3,
                        icon: Icons.groups_rounded,
                        title: 'Group of 3',
                        subtitle: '3 seats together · ₹${t.priceInr} each',
                        price: '₹${t.priceInr * 3}',
                        onTap: () => setState(() {
                          _bookingType = 'GROUP';
                          _seats = 3;
                        }),
                      ),
                    ] else if (t.tableType == NytoTableType.couples)
                      _OptionCard(
                        selected: true,
                        icon: Icons.favorite_rounded,
                        title: '1 couple',
                        subtitle: '2 seats · pair on a table of 3 couples',
                        price: '₹${t.priceInr * 2}',
                        onTap: () {},
                      )
                    else
                      _OptionCard(
                        selected: true,
                        icon: Icons.person_rounded,
                        title: 'Your seat',
                        subtitle: '1 seat · Singles table of 6',
                        price: '₹${t.priceInr}',
                        onTap: () {},
                      ),
                    const SizedBox(height: 20),
                    // Trust & reassurance card (eliminates empty void)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: NytoColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: NytoColors.border),
                      ),
                      child: Column(
                        children: const [
                          _TrustBullet(
                            icon: Icons.auto_awesome_rounded,
                            text: 'Matched by age, social energy & interests',
                          ),
                          SizedBox(height: 10),
                          _TrustBullet(
                            icon: Icons.verified_user_outlined,
                            text: 'Verified guests only — live selfie & DigiLocker',
                          ),
                          SizedBox(height: 10),
                          _TrustBullet(
                            icon: Icons.refresh_rounded,
                            text: 'Refundable before the night starts',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Container(
              height: 1,
              margin: const EdgeInsets.symmetric(horizontal: 28),
              color: NytoColors.cream.withValues(alpha: 0.08),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 16, 28, 24),
              child: GestureDetector(
                onTap: _loading ? null : _continue,
                onTapDown:
                    _loading ? null : (_) => setState(() => _pressed = true),
                onTapCancel:
                    _loading ? null : () => setState(() => _pressed = false),
                child: AnimatedScale(
                  scale: _pressed ? 0.98 : 1,
                  duration: const Duration(milliseconds: 90),
                  child: Container(
                    width: double.infinity,
                    height: 54,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: NytoColors.primaryCta,
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: _loading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            'Continue',
                            style: GoogleFonts.dmSans(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OptionCard extends StatelessWidget {
  const _OptionCard({
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.price,
    required this.onTap,
    this.badge,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final String price;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: NytoGlass.panel(
          borderRadius: 20,
          selected: selected,
          padding: const EdgeInsets.fromLTRB(14, 15, 16, 15),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: selected ? NytoColors.cta : NytoColors.surfaceSoft,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  icon,
                  size: 20,
                  color: selected ? Colors.white : NytoColors.headline,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          title,
                          style: GoogleFonts.dmSans(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: NytoColors.headline,
                          ),
                        ),
                        if (badge != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: NytoColors.cta,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              badge!,
                              style: GoogleFonts.dmSans(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.7,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: GoogleFonts.dmSans(
                        fontSize: 12.5,
                        color: NytoColors.subtext,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                price,
                style: GoogleFonts.dmSans(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: NytoColors.headline,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrustBullet extends StatelessWidget {
  const _TrustBullet({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 17, color: NytoColors.cta),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.dmSans(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: NytoColors.subtext,
            ),
          ),
        ),
      ],
    );
  }
}
