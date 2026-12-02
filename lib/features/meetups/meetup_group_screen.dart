import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/theme/app_theme.dart';
import 'package:nyto_app/core/widgets/nyto_glass.dart';
import 'package:nyto_app/domain/meetup.dart';
import 'package:nyto_app/features/meetups/meetup_detail_screen.dart';

class MeetupGroupScreen extends StatefulWidget {
  const MeetupGroupScreen({super.key, required this.groupId});

  final String groupId;

  @override
  State<MeetupGroupScreen> createState() => _MeetupGroupScreenState();
}

class _MeetupGroupScreenState extends State<MeetupGroupScreen> {
  MeetupGroupSummary? _group;
  List<Meetup> _meetups = const [];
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
      final res = await meetupsApi.getGroup(widget.groupId);
      final g = res['group'];
      final m = res['meetups'];
      if (!mounted) return;
      setState(() {
        _group = g is Map<String, dynamic>
            ? MeetupGroupSummary.fromJson(g)
            : null;
        _meetups = m is List
            ? m
                .whereType<Map<String, dynamic>>()
                .map(Meetup.fromJson)
                .toList()
            : const [];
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
        _error = 'Could not load group.';
        _loading = false;
      });
    }
  }

  Future<void> _toggleJoin() async {
    final group = _group;
    if (group == null || _busy) return;
    setState(() => _busy = true);
    try {
      if (group.joined) {
        await meetupsApi.leaveGroup(group.id);
      } else {
        await meetupsApi.joinGroup(group.id);
      }
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: NytoColors.primaryCta),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final group = _group;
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
                : _error != null || group == null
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
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  group.name,
                                  style: GoogleFonts.dmSerifDisplay(
                                    fontSize: 30,
                                    color: NytoColors.cream,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  group.description ??
                                      'Join the group to follow its meetups. Joining does not reserve a seat.',
                                  style: GoogleFonts.dmSans(
                                    fontSize: 14,
                                    height: 1.4,
                                    color: NytoColors.cream.withValues(alpha: 0.55),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                FilledButton(
                                  onPressed: _busy ? null : _toggleJoin,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: group.joined
                                        ? NytoColors.surfaceSoft
                                        : NytoColors.primaryCta,
                                    foregroundColor: group.joined
                                        ? NytoColors.headline
                                        : NytoColors.onPrimaryCta,
                                    side: group.joined
                                        ? const BorderSide(
                                            color: NytoColors.border,
                                          )
                                        : null,
                                    shape: const StadiumBorder(),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 22,
                                      vertical: 12,
                                    ),
                                  ),
                                  child: Text(
                                    group.joined ? 'Leave group' : 'Join group',
                                    style: GoogleFonts.dmSans(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                              itemCount: _meetups.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, i) {
                                final m = _meetups[i];
                                return InkWell(
                                  onTap: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            MeetupDetailScreen(meetupId: m.id),
                                      ),
                                    );
                                  },
                                  borderRadius: BorderRadius.circular(16),
                                  child: NytoGlass.panel(
                                    borderRadius: 16,
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          m.title,
                                          style: GoogleFonts.dmSans(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                            color: NytoColors.cream,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          m.isFree
                                              ? 'Free · ${m.seatsLeft} left'
                                              : '₹${m.pricing.total} · ${m.seatsLeft} left',
                                          style: GoogleFonts.dmSans(
                                            fontSize: 12,
                                            color: NytoColors.cream
                                                .withValues(alpha: 0.45),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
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
