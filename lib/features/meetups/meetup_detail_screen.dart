import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/theme/app_theme.dart';
import 'package:nyto_app/core/widgets/nyto_glass.dart';
import 'package:nyto_app/domain/meetup.dart';
import 'package:nyto_app/features/meetups/meetup_checkout_screen.dart';
import 'package:nyto_app/features/meetups/meetup_pass_screen.dart';
import 'package:nyto_app/features/verification/verify_identity_hub_screen.dart';

class MeetupDetailScreen extends StatefulWidget {
  const MeetupDetailScreen({super.key, required this.meetupId});

  final String meetupId;

  @override
  State<MeetupDetailScreen> createState() => _MeetupDetailScreenState();
}

class _MeetupDetailScreenState extends State<MeetupDetailScreen> {
  Meetup? _meetup;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await meetupsApi.get(widget.meetupId);
      final raw = res['meetup'];
      if (!mounted) return;
      setState(() {
        _meetup = raw is Map<String, dynamic> ? Meetup.fromJson(raw) : null;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load meetup.';
        _loading = false;
      });
    }
  }

  Future<void> _rsvp() async {
    final meetup = _meetup;
    if (meetup == null || _busy) return;
    setState(() => _busy = true);
    try {
      final res = await meetupsApi.register(meetup.id);
      final regRaw = res['registration'];
      final meetupRaw = res['meetup'];
      if (meetupRaw is Map<String, dynamic>) {
        _meetup = Meetup.fromJson(meetupRaw);
      }
      if (regRaw is! Map<String, dynamic>) return;
      final reg = MeetupRegistration.fromJson(regRaw);
      if (!mounted) return;

      if (reg.status == 'PENDING_PAYMENT') {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => MeetupCheckoutScreen(
              meetup: _meetup!,
              registrationId: reg.id,
            ),
          ),
        );
        await _load();
        return;
      }

      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MeetupPassScreen(
            meetup: _meetup!,
            registration: reg,
          ),
        ),
      );
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 403 &&
          e.message.toLowerCase().contains('verification')) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const VerifyIdentityHubScreen(),
          ),
        );
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: NytoColors.primaryCta),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _when(DateTime dt) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final local = dt.toLocal();
    final day = days[(local.weekday - 1).clamp(0, 6)];
    final h = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final m = local.minute.toString().padLeft(2, '0');
    final ap = local.hour >= 12 ? 'PM' : 'AM';
    return '$day · $h:$m $ap';
  }

  @override
  Widget build(BuildContext context) {
    final meetup = _meetup;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: NytoColors.ground,
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: NytoColors.cta),
            )
          : _error != null || meetup == null
              ? SafeArea(
                  child: Column(
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            size: 18,
                            color: NytoColors.headline,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Center(
                          child: Text(
                            _error ?? 'Not found',
                            style: GoogleFonts.dmSans(
                              color: NytoColors.headline,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: ListView(
                        padding: EdgeInsets.zero,
                        children: [
                          // ── Editorial Atmospheric Cover Hero (Luma / Airbnb style) ──
                          Container(
                            padding: EdgeInsets.fromLTRB(
                              20,
                              MediaQuery.paddingOf(context).top + 12,
                              20,
                              26,
                            ),
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Color(0xFF18181D),
                                  Color(0xFF2B1622),
                                  Color(0xFF4C142B),
                                ],
                              ),
                              borderRadius: BorderRadius.vertical(
                                bottom: Radius.circular(28),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Material(
                                      color: Colors.white.withValues(alpha: 0.14),
                                      shape: const CircleBorder(),
                                      child: InkWell(
                                        onTap: () => Navigator.pop(context),
                                        customBorder: const CircleBorder(),
                                        child: const SizedBox(
                                          width: 40,
                                          height: 40,
                                          child: Icon(
                                            Icons.arrow_back_ios_new_rounded,
                                            size: 17,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const Spacer(),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: meetup.isFree
                                            ? const Color(0xFF0F8A5F)
                                            : NytoColors.cta,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        meetup.isFree
                                            ? 'FREE ENTRY'
                                            : '₹${meetup.pricing.total} TICKET',
                                        style: GoogleFonts.dmSans(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 1.0,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 28),
                                if (meetup.groupName != null) ...[
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.groups_rounded,
                                        size: 14,
                                        color: NytoColors.ctaSoft,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        meetup.groupName!.toUpperCase(),
                                        style: GoogleFonts.dmSans(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 1.3,
                                          color: Colors.white.withValues(alpha: 0.8),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                ],
                                Text(
                                  meetup.title,
                                  style: GoogleFonts.dmSerifDisplay(
                                    fontSize: 32,
                                    height: 1.12,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // ── Structured Logistics Card ──
                                NytoGlass.panel(
                                  borderRadius: 20,
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    children: [
                                      _InfoRow(
                                        icon: Icons.calendar_today_rounded,
                                        iconBg: NytoColors.ctaTint,
                                        iconFg: NytoColors.cta,
                                        title: _when(meetup.startsAt),
                                        subtitle: 'Arrive 10 mins early to meet the group',
                                      ),
                                      const Padding(
                                        padding: EdgeInsets.symmetric(vertical: 12),
                                        child: Divider(
                                          height: 1,
                                          color: NytoColors.border,
                                        ),
                                      ),
                                      _InfoRow(
                                        icon: Icons.location_on_rounded,
                                        iconBg: NytoColors.surfaceSoft,
                                        iconFg: NytoColors.headline,
                                        title: meetup.publicLocation,
                                        subtitle:
                                            'Exact door pin unlocks after you RSVP',
                                      ),
                                      if (meetup.groupName != null) ...[
                                        const Padding(
                                          padding: EdgeInsets.symmetric(
                                            vertical: 12,
                                          ),
                                          child: Divider(
                                            height: 1,
                                            color: NytoColors.border,
                                          ),
                                        ),
                                        _InfoRow(
                                          icon: Icons.verified_rounded,
                                          iconBg: NytoColors.mossSoft,
                                          iconFg: NytoColors.moss,
                                          title: meetup.groupName!,
                                          subtitle: 'Hosted by a NYTO community',
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 16),
                                // ── Live Attendance Capacity Bar ──
                                NytoGlass.panel(
                                  borderRadius: 20,
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            'Spots availability',
                                            style: GoogleFonts.dmSans(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700,
                                              color: NytoColors.headline,
                                            ),
                                          ),
                                          const Spacer(),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: meetup.isFull
                                                  ? NytoColors.surfaceSoft
                                                  : NytoColors.mossSoft,
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              meetup.isFull
                                                  ? 'Full'
                                                  : '${meetup.seatsLeft} of ${meetup.capacity} left',
                                              style: GoogleFonts.dmSans(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: meetup.isFull
                                                    ? NytoColors.muted
                                                    : NytoColors.moss,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(999),
                                        child: LinearProgressIndicator(
                                          minHeight: 7,
                                          value: meetup.capacity > 0
                                              ? ((meetup.capacity -
                                                          meetup.seatsLeft) /
                                                      meetup.capacity)
                                                  .clamp(0.06, 1.0)
                                              : 0.1,
                                          backgroundColor:
                                              NytoColors.surfaceSoft,
                                          valueColor:
                                              const AlwaysStoppedAnimation(
                                            NytoColors.cta,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 20),
                                Text(
                                  'ABOUT THIS MEETUP',
                                  style: GoogleFonts.dmSans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.3,
                                    color: NytoColors.muted,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                NytoGlass.panel(
                                  borderRadius: 20,
                                  padding: const EdgeInsets.all(18),
                                  child: Text(
                                    meetup.description?.trim().isNotEmpty == true
                                        ? meetup.description!
                                        : 'A curated NYTO community meetup. Exact door location and group chat unlock right after you RSVP${meetup.isFree ? '' : ' and complete checkout'}.',
                                    style: GoogleFonts.dmSans(
                                      fontSize: 14.5,
                                      height: 1.55,
                                      color: NytoColors.headline,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    // ── Sticky Airbnb / Luma Checkout Footer ──
                    Container(
                      padding: EdgeInsets.fromLTRB(
                        20,
                        14,
                        20,
                        14 + bottomInset,
                      ),
                      decoration: BoxDecoration(
                        color: NytoColors.surfaceElevated,
                        border: const Border(
                          top: BorderSide(color: NytoColors.border),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.05),
                            blurRadius: 16,
                            offset: const Offset(0, -4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  meetup.isFree
                                      ? 'Free'
                                      : '₹${meetup.pricing.total}',
                                  style: GoogleFonts.dmSerifDisplay(
                                    fontSize: 24,
                                    height: 1.1,
                                    color: NytoColors.headline,
                                  ),
                                ),
                                Text(
                                  meetup.isFree
                                      ? 'Instant RSVP'
                                      : 'Includes GST',
                                  style: GoogleFonts.dmSans(
                                    fontSize: 12,
                                    color: NytoColors.subtext,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            flex: 2,
                            child: FilledButton(
                              onPressed: meetup.iAmIn
                                  ? () {
                                      final reg = meetup.myRegistration!;
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => MeetupPassScreen(
                                            meetup: meetup,
                                            registration: reg,
                                          ),
                                        ),
                                      );
                                    }
                                  : (meetup.isFull || _busy)
                                      ? null
                                      : _rsvp,
                              style: FilledButton.styleFrom(
                                backgroundColor: NytoColors.primaryCta,
                                foregroundColor: NytoColors.onPrimaryCta,
                                disabledBackgroundColor: NytoColors.surfaceSoft,
                                disabledForegroundColor: NytoColors.muted,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                ),
                                shape: const StadiumBorder(),
                              ),
                              child: Text(
                                meetup.iAmIn
                                    ? 'View pass'
                                    : meetup.isFull
                                        ? 'Full'
                                        : _busy
                                            ? 'Working…'
                                            : meetup.isFree
                                                ? 'I’m going'
                                                : 'Get ticket',
                                style: GoogleFonts.dmSans(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.iconBg,
    required this.iconFg,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconFg;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: iconBg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 19, color: iconFg),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.dmSans(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: NytoColors.headline,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: GoogleFonts.dmSans(
                  fontSize: 12.5,
                  color: NytoColors.subtext,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
