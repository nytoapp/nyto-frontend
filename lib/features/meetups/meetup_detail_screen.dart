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
        SnackBar(content: Text(e.message), backgroundColor: NytoColors.surface),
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
    return Scaffold(
      backgroundColor: NytoColors.brandInk,
      body: Stack(
        children: [
          const NytoAmbientField(intense: true),
          SafeArea(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: NytoColors.cta),
                  )
                : _error != null || meetup == null
                    ? Center(
                        child: Text(
                          _error ?? 'Not found',
                          style: GoogleFonts.dmSans(color: NytoColors.cream),
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 4, 16, 0),
                            child: Row(
                              children: [
                                IconButton(
                                  onPressed: () => Navigator.pop(context),
                                  icon: Icon(
                                    Icons.arrow_back_ios_new_rounded,
                                    size: 18,
                                    color: NytoColors.cream.withValues(alpha: 0.85),
                                  ),
                                ),
                                Text(
                                  meetup.isFree ? 'FREE' : 'TICKET',
                                  style: GoogleFonts.dmSans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.4,
                                    color: NytoColors.ctaSoft,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: ListView(
                              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                              children: [
                                Text(
                                  meetup.title,
                                  style: GoogleFonts.dmSerifDisplay(
                                    fontSize: 32,
                                    height: 1.15,
                                    color: NytoColors.cream,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  _when(meetup.startsAt),
                                  style: GoogleFonts.dmSans(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: NytoColors.cream.withValues(alpha: 0.7),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  meetup.publicLocation,
                                  style: GoogleFonts.dmSans(
                                    fontSize: 13,
                                    color: NytoColors.cream.withValues(alpha: 0.45),
                                  ),
                                ),
                                if (meetup.groupName != null) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    meetup.groupName!,
                                    style: GoogleFonts.dmSans(
                                      fontSize: 13,
                                      color: NytoColors.ctaSoft,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 18),
                                NytoGlass.panel(
                                  borderRadius: 18,
                                  padding: const EdgeInsets.all(16),
                                  child: Text(
                                    meetup.description?.trim().isNotEmpty == true
                                        ? meetup.description!
                                        : 'A NYTO meetup. Exact door location unlocks after you RSVP${meetup.isFree ? '' : ' and pay'}.',
                                    style: GoogleFonts.dmSans(
                                      fontSize: 14,
                                      height: 1.45,
                                      color: NytoColors.cream.withValues(alpha: 0.72),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  meetup.isFull
                                      ? 'Full'
                                      : '${meetup.seatsLeft} spots left · ${meetup.capacity} capacity',
                                  style: GoogleFonts.dmSans(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: NytoColors.cream.withValues(alpha: 0.5),
                                  ),
                                ),
                                if (!meetup.isFree) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    '₹${meetup.pricing.total} incl. GST',
                                    style: GoogleFonts.dmSerifDisplay(
                                      fontSize: 24,
                                      color: NytoColors.cream,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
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
                                backgroundColor: NytoColors.cta,
                                foregroundColor: Colors.white,
                                disabledBackgroundColor:
                                    NytoColors.cream.withValues(alpha: 0.12),
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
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
