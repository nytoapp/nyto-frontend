import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/features/explore/explore_format.dart';
import 'package:nyto_app/features/gate/join_card.dart';
import 'package:nyto_app/features/spares/data/spare_models.dart';
import 'package:nyto_app/features/spares/data/spare_repository.dart';
import 'package:nyto_app/features/spares/widgets/spare_card.dart';

/// One spare spot: what, when, where and how far, with Directions and Claim.
class SpareScreen extends StatefulWidget {
  const SpareScreen({super.key, required this.initial});

  final Spare initial;

  /// Returns true when something changed (claimed, released, taken down).
  static Future<bool?> open(BuildContext context, Spare spare) =>
      Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => SpareScreen(initial: spare)));

  @override
  State<SpareScreen> createState() => _SpareScreenState();
}

class _SpareScreenState extends State<SpareScreen> {
  late Spare _s = widget.initial;
  bool _busy = false;
  bool _changed = false;
  int _count = 1;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final pos = await UserPosition.lastKnown();
      final fresh = await spareRepository.detail(_s.id, lat: pos?.latitude, lng: pos?.longitude);
      if (mounted) setState(() => _s = fresh);
    } catch (_) {
      // Keep what we have; the actions report their own errors.
    }
  }

  Future<void> _run(Future<Spare> Function() action, String done, IconData icon) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final next = await action();
      if (!mounted) return;
      final distance = _s.distanceKm;
      setState(() {
        _s = next.distanceKm == null && distance != null ? next.withDistance(distance) : next;
        _changed = true;
      });
      HapticFeedback.mediumImpact();
      showDsToast(context, done, icon: icon);
    } catch (e) {
      if (mounted) showDsToast(context, e.toString(), icon: LucideIcons.circleAlert);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _claim() async {
    final face = JoinFace(
      icon: s.kind.icon,
      eyebrow: 'Claim this ${s.kind.unit.toLowerCase()}',
      title: s.title,
      line: '${ExploreFormat.when(s.startsAt)} · ${s.place}',
      photo: s.kind.photo,
      category: s.kind.category,
    );
    if (!await requireMember(context, face: face) || !mounted) return;
    await _run(() => spareRepository.claim(s.id, _count), 'It’s yours. ${s.posterName} knows you’re coming.', LucideIcons.partyPopper);
  }

  Future<void> _release() async {
    final yes = await _confirm(title: 'Give it back?', line: 'Someone else nearby can claim it straight away.', action: 'Give it back');
    if (yes == true) await _run(() => spareRepository.unclaim(s.id), 'Released. Thanks for letting it go.', LucideIcons.undo2);
  }

  Future<void> _takeDown() async {
    final who = s.claimers.isEmpty ? '' : ' ${s.claimers.map((c) => c.firstName).join(', ')} will see it’s off.';
    final yes = await _confirm(title: 'Take this down?', line: 'It disappears from Explore.$who', action: 'Take it down', danger: true);
    if (yes == true) await _run(() => spareRepository.cancel(s.id), 'Taken down.', LucideIcons.check);
  }

  Future<void> _report() async {
    final reason = await showDsSheet<String>(
      context,
      title: 'What’s wrong?',
      subtitle: 'Reports are private. We review every one.',
      builder: (ctx) => Column(
        children: [
          for (final r in const ['Looks like a scam', 'Asking more than the ticket price', 'Fake or already used', 'Something else'])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: DsCard(
                onTap: () => Navigator.of(ctx).pop(r),
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(child: Text(r, style: DsText.label)),
                    Icon(LucideIcons.chevronRight, size: 18, color: DsColors.faint),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (reason == null || !mounted) return;
    try {
      await spareRepository.report(s.id, reason);
      if (mounted) showDsToast(context, 'Thanks. We’ll take a look.', icon: LucideIcons.shieldCheck);
    } catch (e) {
      if (mounted) showDsToast(context, e.toString(), icon: LucideIcons.circleAlert);
    }
  }

  Future<bool?> _confirm({required String title, required String line, required String action, bool danger = false}) {
    return showDsSheet<bool>(
      context,
      title: title,
      subtitle: line,
      builder: (ctx) => Row(
        children: [
          Expanded(
            child: DsButton('Keep it', style: DsButtonStyle.outline, onTap: () => Navigator.of(ctx).pop(false)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DsButton(action, style: danger ? DsButtonStyle.danger : DsButtonStyle.ink, onTap: () => Navigator.of(ctx).pop(true)),
          ),
        ],
      ),
    );
  }

  Future<void> _showTicket() async {
    final bytes = spareRepository.ticket(s.id);
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => TicketViewer(bytes: bytes, title: s.title, seats: s.seats),
    );
  }

  Spare get s => _s;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        backgroundColor: DsColors.canvas,
        body: AnnotatedRegion<SystemUiOverlayStyle>(
          value: DsSystemUi.onPhoto,
          child: Column(
            children: [
              Expanded(
                child: RefreshIndicator(
                  color: DsColors.terracotta,
                  onRefresh: _refresh,
                  child: ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      _Hero(spare: s, top: top, onBack: () => Navigator.of(context).pop(_changed), onReport: s.isPoster ? null : _report),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 18, DsSpace.gutter, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (s.claimed && s.state != SpareState.cancelled) ...[_YoureIn(spare: s), const SizedBox(height: 14)],
                            if (s.state == SpareState.cancelled && !s.isPoster) ...[_TakenDown(spare: s), const SizedBox(height: 14)],
                            _Facts(spare: s),
                            const SizedBox(height: 14),
                            _WhereCard(spare: s),
                            if (s.seats != null || s.kind == SpareKind.movie) ...[
                              const SizedBox(height: 14),
                              _TicketCard(spare: s, onShow: _showTicket),
                            ],
                            if (s.note != null && s.note!.isNotEmpty) ...[
                              const SizedBox(height: 14),
                              DsCard(
                                padding: const EdgeInsets.all(16),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(LucideIcons.quote, size: 18, color: DsColors.muted),
                                    const SizedBox(width: 12),
                                    Expanded(child: Text(s.note!, style: DsText.body)),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            _PosterCard(spare: s),
                            const SizedBox(height: 14),
                            _HowItWorks(spare: s),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              DsActionBar(leading: _leading(), action: _action()),
            ],
          ),
        ),
      ),
    );
  }

  Widget? _leading() {
    if (!s.canClaim || s.spotsLeft < 2) return null;
    final max = s.spotsLeft.clamp(1, 10);
    return Row(
      children: [
        _Round(icon: LucideIcons.minus, onTap: _count > 1 ? () => setState(() => _count--) : null),
        Expanded(
          child: Text(s.kind.units(_count), textAlign: TextAlign.center, style: DsText.label),
        ),
        _Round(icon: LucideIcons.plus, onTap: _count < max ? () => setState(() => _count++) : null),
      ],
    );
  }

  Widget _action() {
    if (s.isPoster) {
      if (s.state == SpareState.cancelled) return const DsButton('Taken down', onTap: null);
      return DsButton('Take it down', style: DsButtonStyle.outline, icon: LucideIcons.trash2, loading: _busy, onTap: _takeDown);
    }
    if (s.claimed) {
      return Row(
        children: [
          Expanded(
            child: DsButton('Directions', style: DsButtonStyle.brand, icon: LucideIcons.navigation, onTap: () => openDirections(s)),
          ),
          const SizedBox(width: 10),
          DsButton('Give back', style: DsButtonStyle.outline, loading: _busy, onTap: s.state == SpareState.closed ? null : _release),
        ],
      );
    }
    final label = switch (s.state) {
      SpareState.open => 'Claim ${s.kind.units(_count)}',
      SpareState.full => 'All taken',
      SpareState.closed => 'Claims closed',
      SpareState.cancelled => 'Taken down',
    };
    return DsButton(
      label,
      style: DsButtonStyle.brand,
      icon: s.state == SpareState.open ? LucideIcons.hand : null,
      loading: _busy,
      onTap: s.state == SpareState.open ? _claim : null,
    );
  }
}

class _Round extends StatelessWidget {
  const _Round({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => DsIconButton(icon, onTap: onTap);
}

class _Hero extends StatelessWidget {
  const _Hero({required this.spare, required this.top, required this.onBack, required this.onReport});

  final Spare spare;
  final double top;
  final VoidCallback onBack;
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    final s = spare;
    return SizedBox(
      height: 300 + top,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DsPhoto(s.kind.photo, category: s.kind.category),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x66000000), Color(0x00000000), Color(0xCC000000)],
                stops: [0, 0.4, 1],
              ),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            top: top + 8,
            child: Row(
              children: [
                _Glass(icon: LucideIcons.arrowLeft, label: 'Back', onTap: onBack),
                const Spacer(),
                if (onReport != null) _Glass(icon: LucideIcons.flag, label: 'Report', onTap: onReport!),
              ],
            ),
          ),
          Positioned(
            left: DsSpace.gutter,
            right: DsSpace.gutter,
            bottom: 20,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    DsGlassPill(s.kind.unit, icon: s.kind.icon),
                    if (s.distanceLabel != null) DsGlassPill('${s.distanceLabel} away', icon: LucideIcons.navigation),
                  ],
                ),
                const SizedBox(height: 12),
                Text(s.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: DsText.title1.c(Colors.white)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Glass extends StatelessWidget {
  const _Glass({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.32),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
          ),
          child: Icon(icon, size: 19, color: Colors.white),
        ),
      ),
    );
  }
}

/// When · How many · Price, at a glance.
class _Facts extends StatelessWidget {
  const _Facts({required this.spare});

  final Spare spare;

  @override
  Widget build(BuildContext context) {
    final s = spare;
    Widget cell(IconData icon, String label, String value, String? sub, {Color? tone}) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: DsColors.muted),
              const SizedBox(width: 5),
              Text(label.toUpperCase(), style: DsText.micro.c(DsColors.muted)),
            ],
          ),
          const SizedBox(height: 6),
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.label.c(tone ?? DsColors.ink)),
          if (sub != null) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.caption),
        ],
      ),
    );
    final divider = Container(width: 1, height: 44, margin: const EdgeInsets.symmetric(horizontal: 12), color: DsColors.border);
    final face = s.faceValue;
    return DsCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          cell(LucideIcons.clock, 'When', ExploreFormat.time(s.startsAt), NytoFormatShort.day(s.startsAt)),
          divider,
          cell(s.kind.icon, 'Left', s.kind.units(s.spotsLeft), 'of ${s.spots}'),
          divider,
          cell(LucideIcons.indianRupee, 'Price', s.priceLabel, switch (s.pricePerSpot) {
            null => 'Your share',
            0 => 'Nothing to pay',
            final p when s.kind == SpareKind.movie && face != null && p < face => 'Was ₹$face',
            _ => 'Pay ${s.posterName}',
          }, tone: s.pricePerSpot == 0 ? DsColors.emeraldDeep : null),
        ],
      ),
    );
  }
}

abstract final class NytoFormatShort {
  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  /// "Today", "Tomorrow" or "Sat, 27 Dec".
  static String day(DateTime d) {
    final now = DateTime.now();
    final days = DateTime(d.year, d.month, d.day).difference(DateTime(now.year, now.month, now.day)).inDays;
    if (days == 0) return 'Today';
    if (days == 1) return 'Tomorrow';
    return '${_days[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]}';
  }
}

class _WhereCard extends StatelessWidget {
  const _WhereCard({required this.spare});

  final Spare spare;

  @override
  Widget build(BuildContext context) {
    final s = spare;
    final km = s.nearbyKmValue;
    final travel = km == null
        ? null
        : '~${TravelEstimate.cabMinutes(km)} min by cab${km < 2.5 ? ' · ${TravelEstimate.walkMinutes(km)} min walk' : ''}';
    return DsCard(
      onTap: () => openDirections(s),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: DsColors.terracottaSoft, borderRadius: BorderRadius.circular(DsRadius.sm)),
            child: const Icon(LucideIcons.mapPin, color: DsColors.terracotta),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.venueName, maxLines: 2, overflow: TextOverflow.ellipsis, style: DsText.label),
                const SizedBox(height: 2),
                Text(
                  [
                    if (s.area != null && s.area!.isNotEmpty) s.area!,
                    if (s.distanceLabel != null) '${s.distanceLabel} away',
                  ].join(' · ').ifEmpty('Hyderabad'),
                  style: DsText.caption,
                ),
                if (travel != null) Text(travel, style: DsText.caption.c(DsColors.terracotta)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: DsColors.ink, borderRadius: BorderRadius.circular(DsRadius.pill)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.navigation, size: 14, color: DsColors.onInk),
                const SizedBox(width: 6),
                Text('Go', style: DsText.labelSm.c(DsColors.onInk)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

/// Seats, and the ticket itself once it unlocks an hour before the show.
class _TicketCard extends StatefulWidget {
  const _TicketCard({required this.spare, required this.onShow});

  final Spare spare;
  final VoidCallback onShow;

  @override
  State<_TicketCard> createState() => _TicketCardState();
}

class _TicketCardState extends State<_TicketCard> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // Re-check every half minute so the ticket unlocks without a refresh.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.spare;
    final unlocksAt = s.ticketUnlocksAt;
    final unlocked = s.isPoster || (s.claimed && unlocksAt != null && !DateTime.now().isBefore(unlocksAt));
    final String title;
    final String line;
    if (!s.hasTicket) {
      title = s.seats == null ? 'Seats shown after you claim' : 'Seats ${s.seats}';
      line = s.isPoster ? 'No ticket added. Share it with whoever claims.' : '${s.posterName} shares the ticket with you.';
    } else if (s.isPoster) {
      title = 'Seats ${s.seats ?? ''}'.trim();
      line = 'Your ticket is added. It unlocks for them an hour before.';
    } else if (!s.claimed) {
      title = 'Ticket added by ${s.posterName}';
      line = 'Claim it and the ticket unlocks here an hour before the show.';
    } else if (unlocked) {
      title = 'Seats ${s.seats ?? ''} · ticket ready'.trim();
      line = 'Tap to show it at the entrance.';
    } else {
      title = 'Seats ${s.seats ?? ''}'.trim();
      line = 'Your ticket unlocks at ${ExploreFormat.time(unlocksAt!)}, an hour before.';
    }
    final canShow = s.hasTicket && unlocked;
    return DsCard(
      onTap: canShow ? widget.onShow : null,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: canShow ? DsColors.violet : DsColors.violetSoft,
              borderRadius: BorderRadius.circular(DsRadius.sm),
            ),
            child: Icon(canShow ? LucideIcons.ticket : LucideIcons.lockKeyhole, color: canShow ? Colors.white : DsColors.violet),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: DsText.label),
                const SizedBox(height: 2),
                Text(line, style: DsText.caption),
              ],
            ),
          ),
          if (canShow) Icon(LucideIcons.chevronRight, size: 18, color: DsColors.faint),
        ],
      ),
    );
  }
}

class _PosterCard extends StatelessWidget {
  const _PosterCard({required this.spare});

  final Spare spare;

  @override
  Widget build(BuildContext context) {
    final s = spare;
    if (s.isPoster) {
      final going = s.claimers;
      return DsCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(going.isEmpty ? 'No one has claimed it yet' : 'Claimed by', style: DsText.label),
            const SizedBox(height: 4),
            if (going.isEmpty)
              Text('People nearby see it on Explore. You’ll know when someone claims it.', style: DsText.caption)
            else
              for (final c in going)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      _Initial(name: c.firstName),
                      const SizedBox(width: 10),
                      Expanded(child: Text(c.firstName, style: DsText.bodyStrong)),
                      Text(s.kind.units(c.count), style: DsText.caption),
                    ],
                  ),
                ),
          ],
        ),
      );
    }
    return DsCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          _Initial(name: s.posterName),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text('Posted by ${s.posterName}', overflow: TextOverflow.ellipsis, style: DsText.label),
                    ),
                    if (s.posterVerified) ...[
                      const SizedBox(width: 6),
                      Icon(LucideIcons.badgeCheck, size: 16, color: DsColors.emeraldDeep),
                    ],
                  ],
                ),
                Text(s.posterVerified ? 'Verified NYTO member' : 'NYTO member', style: DsText.caption),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Initial extends StatelessWidget {
  const _Initial({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: const BoxDecoration(gradient: DsGradients.brand, shape: BoxShape.circle),
      child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(), style: DsText.label.c(Colors.white)),
    );
  }
}

class _HowItWorks extends StatelessWidget {
  const _HowItWorks({required this.spare});

  final Spare spare;

  @override
  Widget build(BuildContext context) {
    final s = spare;
    final lines = <(IconData, String)>[
      (
        LucideIcons.heartHandshake,
        'Free on NYTO. ${switch (s.pricePerSpot) {
          0 => 'This one costs nothing.',
          null => 'Everyone pays their own share of the bill.',
          _ => 'Pay ${s.posterName} directly when you meet.',
        }}',
      ),
      if (s.kind == SpareKind.movie) (LucideIcons.shieldCheck, 'Free or exactly the printed price. NYTO never allows more.'),
      if (s.kind == SpareKind.movie) (LucideIcons.lockKeyhole, 'The ticket unlocks for you an hour before the show.'),
      (LucideIcons.clock, 'You can take it right up to the start time.'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('HOW IT WORKS', style: DsText.eyebrow.c(DsColors.muted)),
        const SizedBox(height: 10),
        for (final (icon, text) in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 17, color: DsColors.terracotta),
                const SizedBox(width: 10),
                Expanded(child: Text(text, style: DsText.callout)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Full-screen view of a ticket image, pinch to zoom. Shared by spare
/// spots and plan tickets a host sends.
class TicketViewer extends StatelessWidget {
  const TicketViewer({super.key, required this.bytes, required this.title, this.seats});

  final Future<Uint8List> bytes;
  final String title;
  final String? seats;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, textAlign: TextAlign.center, style: DsText.title4.c(Colors.white)),
          if (seats != null) Text('Seats $seats', style: DsText.caption.c(Colors.white70)),
          const SizedBox(height: 14),
          Flexible(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(DsRadius.lg),
              child: FutureBuilder<Uint8List>(
                future: bytes,
                builder: (context, snap) {
                  if (snap.hasError) {
                    return Container(
                      padding: const EdgeInsets.all(24),
                      color: DsColors.card,
                      child: Text(
                        snap.error is ApiException ? (snap.error! as ApiException).message : 'Couldn’t open the ticket. Try again.',
                        textAlign: TextAlign.center,
                        style: DsText.callout,
                      ),
                    );
                  }
                  if (!snap.hasData) {
                    return const SizedBox(
                      height: 240,
                      child: Center(child: CircularProgressIndicator(color: Colors.white)),
                    );
                  }
                  return InteractiveViewer(maxScale: 4, child: Image.memory(snap.data!, fit: BoxFit.contain));
                },
              ),
            ),
          ),
          const SizedBox(height: 14),
          DsButton('Done', style: DsButtonStyle.outline, size: DsButtonSize.md, onTap: () => Navigator.of(context).pop()),
        ],
      ),
    );
  }
}

/// The claimer sees, first, that it is theirs and what to do next.
class _YoureIn extends StatelessWidget {
  const _YoureIn({required this.spare});

  final Spare spare;

  @override
  Widget build(BuildContext context) {
    final s = spare;
    final pay = switch (s.pricePerSpot) {
      0 => 'Nothing to pay.',
      null => 'Split the bill at the table.',
      final p => 'Pay ${s.posterName} ₹${p * s.claimedCount} when you meet.',
    };
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: DsColors.emeraldSoft,
        borderRadius: BorderRadius.circular(DsRadius.lg),
        border: Border.all(color: DsColors.emeraldDeep.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: DsColors.emeraldDeep, shape: BoxShape.circle),
            child: Icon(LucideIcons.check, color: DsColors.onInk, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('You’re in · ${s.kind.units(s.claimedCount)}', style: DsText.label.c(DsColors.emeraldDeep)),
                const SizedBox(height: 2),
                Text(pay, style: DsText.caption.c(DsColors.ink2)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TakenDown extends StatelessWidget {
  const _TakenDown({required this.spare});

  final Spare spare;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: DsColors.dangerSoft, borderRadius: BorderRadius.circular(DsRadius.lg)),
      child: Row(
        children: [
          Icon(LucideIcons.circleSlash, color: DsColors.danger),
          const SizedBox(width: 12),
          Expanded(child: Text('${spare.posterName} took this down. It’s no longer happening.', style: DsText.label)),
        ],
      ),
    );
  }
}
