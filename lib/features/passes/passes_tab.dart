import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/prefs/city_prefs.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/explore/data/explore_repository.dart';
import 'package:nyto_app/features/explore/explore_format.dart';
import 'package:nyto_app/features/explore/plan_detail_screen.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/features/chats/data/chats_models.dart' show EntryPass;
import 'package:nyto_app/features/host/host_plan_screen.dart';
import 'package:nyto_app/features/host/hosted_plan_screen.dart';
import 'package:nyto_app/features/chats/group_chat_screen.dart';
import 'package:nyto_app/features/chats/widgets/chat_kit.dart';
import 'package:nyto_app/features/passes/data/passes_models.dart';
import 'package:nyto_app/features/settings/open_ticket_sheet.dart';
import 'package:nyto_app/features/spares/data/spare_models.dart';
import 'package:nyto_app/features/spares/data/spare_repository.dart';
import 'package:nyto_app/features/spares/spare_screen.dart';
import 'package:nyto_app/features/spares/widgets/spare_card.dart';
import 'package:share_plus/share_plus.dart';

/// Passes tab: entry codes for what's coming up, history, and plans you host.
class PassesTab extends StatefulWidget {
  const PassesTab({super.key, this.active = false, this.onExplore});

  final bool active;
  final VoidCallback? onExplore;

  @override
  State<PassesTab> createState() => _PassesTabState();
}

enum _Lane { upcoming, past, hosted }

class _PassesTabState extends State<PassesTab> {
  _Lane _lane = _Lane.upcoming;
  PassBook? _book;
  bool _loading = true;
  String? _error;

  /// Spares the member claimed (Upcoming) and posted (Hosted).
  List<Spare> _claimed = const [];
  List<Spare> _posted = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant PassesTab old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _load(silent: true);
  }

  Future<void> _host() async {
    final published = await HostPlanScreen.open(context);
    if (published == true && mounted) await _load(silent: true);
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final spares = _loadSpares();
      final book = await passesRepository.load();
      await spares;
      if (!mounted) return;
      setState(() {
        _book = book;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!silent || _book == null) _error = _describe(e);
      });
    }
  }

  /// Optional: Passes still work if spares don't load.
  Future<void> _loadSpares() async {
    try {
      final mine = await spareRepository.mine();
      if (!mounted) return;
      _claimed = mine.claimed;
      _posted = mine.posted.where((s) => s.state != SpareState.cancelled).toList(growable: false);
    } catch (_) {}
  }

  Future<void> _openSpare(Spare s) async {
    final changed = await SpareScreen.open(context, s);
    if (changed == true && mounted) await _load(silent: true);
  }

  List<Widget> get _claimedRows => [for (final s in _claimed) SparePassRow(spare: s, onOpen: () => _openSpare(s))];
  List<Widget> get _postedRows => [for (final s in _posted) SparePassRow(spare: s, onOpen: () => _openSpare(s))];

  static String _describe(Object e) => switch (e) {
    ApiException(:final message) => message,
    TimeoutException() => 'The connection is slow. Pull down to try again.',
    _ => 'Couldn’t reach NYTO. Pull down to try again.',
  };

  Future<void> _manage(Pass pass) async {
    final cancelled = await ManagePassSheet.show(context, pass);
    if (cancelled == true && mounted) {
      await _load(silent: true);
    }
  }

  Future<void> _openChat(Pass p) async {
    HapticFeedback.selectionClick();
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => GroupChatScreen(ref: p.chat)));
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: DsColors.canvas,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: DsColors.border)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(header: true, child: Text('Your passes', style: DsText.title1)),
                const SizedBox(height: 4),
                Text('Tickets, passes and entry codes, all in one place.', style: DsText.caption),
                const SizedBox(height: 12),
                DsSegmented(
                  items: const ['Upcoming', 'Past', 'Hosted'],
                  index: _lane.index,
                  badges: {if ((_book?.upcoming.length ?? 0) + _claimed.length > 0) 0: (_book?.upcoming.length ?? 0) + _claimed.length},
                  onChanged: (i) => setState(() => _lane = _Lane.values[i]),
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: DsColors.terracotta,
              onRefresh: _load,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: KeyedSubtree(key: ValueKey(_lane), child: _body()),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body() {
    final book = _book;
    if (_loading && book == null) return const _Skeleton();
    if (_error != null && book == null) {
      return _list([
        ChatsEmpty(
          icon: LucideIcons.wifiOff,
          title: 'Passes didn’t load',
          body: _error!,
          action: DsButton('Try again', size: DsButtonSize.md, onTap: _load),
        ),
      ]);
    }
    final b = book!;
    Widget empty(String title, String body) => ChatsEmpty(
      icon: LucideIcons.ticket,
      title: title,
      body: body,
      action: widget.onExplore == null
          ? null
          : DsButton('Explore plans', style: DsButtonStyle.ink, size: DsButtonSize.md, onTap: widget.onExplore),
    );
    return switch (_lane) {
      _Lane.upcoming =>
        b.upcoming.isEmpty && _claimed.isEmpty
            ? _list([
                b.past.isEmpty
                    ? empty('Nothing booked yet', 'Pick a plan on Explore. Your entry code lands here the moment you book.')
                    : empty('Nothing coming up', 'Your next plan is one tap away. Entry codes land here the moment you book.'),
                const _SoonPicks(),
              ])
            : _list([
                ..._claimedRows,
                for (final p in b.upcoming) _PassCard(pass: p, onManage: () => _manage(p), onChat: () => _openChat(p)),
              ]),
      _Lane.past =>
        b.past.isEmpty
            ? _list([empty('No past plans yet', 'Plans you’ve been to, missed or cancelled show up here.')])
            : _list([for (final p in b.past) _PassCard(pass: p)]),
      _Lane.hosted =>
        b.hosted.isEmpty && _posted.isEmpty
            ? _list([
                ChatsEmpty(
                  icon: LucideIcons.sparkles,
                  title: 'You haven’t hosted yet',
                  body: 'Post a plan for up to 8 people. Pick a place and a time, and NYTO fills the spots.',
                  action: DsButton('Host a plan', style: DsButtonStyle.ink, size: DsButtonSize.md, onTap: _host),
                ),
              ])
            : _list([..._postedRows, for (final h in b.hosted) _HostedCard(plan: h)]),
    };
  }

  Widget _list(List<Widget> children) => ListView.separated(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
    itemCount: children.length,
    separatorBuilder: (_, __) => const SizedBox(height: 14),
    itemBuilder: (_, i) => children[i],
  );
}

// ── Pass card ──────────────────────────────────────────────────────────────

class _PassCard extends StatelessWidget {
  const _PassCard({required this.pass, this.onManage, this.onChat});
  final Pass pass;
  final VoidCallback? onManage;
  final VoidCallback? onChat;

  bool get _upcoming => pass.status == PassStatus.confirmed && onManage != null;

  void _shareWithCrew() {
    final p = pass;
    SharePlus.instance.share(
      ShareParams(
        text:
            'I’ve booked ${p.seats} spots for ${p.title} · ${ChatClock.plan(p.startsAt)} · ${p.place}. '
            'One’s yours! Show code ${p.code ?? ''} at the door, or find the plan on NYTO.',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = pass;
    final faded = p.status == PassStatus.cancelled || p.status == PassStatus.noShow;
    return Opacity(
      opacity: faded ? 0.78 : 1,
      child: DsCard(
        padding: EdgeInsets.zero,
        clip: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 120,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DsPhoto(p.coverImageUrl, category: p.category),
                  const DecoratedBox(decoration: BoxDecoration(gradient: DsGradients.photo)),
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 12,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(ChatClock.plan(p.startsAt), style: DsText.micro.c(DsColors.dateGold)),
                        const SizedBox(height: 2),
                        Text(
                          p.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DsText.title4.copyWith(color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                  if (!_upcoming) Positioned(top: 12, right: 12, child: _StatusBadge(pass: p)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_upcoming && p.code != null) _CodeBox(pass: p, onManage: onManage!),
                  if (_upcoming && p.code == null) Text('Your entry code appears here shortly.', style: DsText.caption),
                  if (_upcoming && p.ticketSent) ...[const SizedBox(height: 10), _TicketStrip(pass: p)],
                  if (_upcoming) const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(LucideIcons.mapPin, size: 13, color: DsColors.muted),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          p.place.isEmpty ? p.spotsLine : '${p.spotsLine} · ${p.place}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DsText.micro.c(DsColors.ink2),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(_money(p), style: DsText.micro.c(DsColors.muted)),
                    ],
                  ),
                  if (_upcoming && onChat != null) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DsButton(
                            'Group chat',
                            icon: LucideIcons.messageCircle,
                            style: DsButtonStyle.soft,
                            size: DsButtonSize.sm,
                            expand: true,
                            onTap: onChat,
                          ),
                        ),
                        // Group bookings: send the plan to the friends you booked for.
                        if (p.seats > 1) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: DsButton(
                              'Invite crew',
                              icon: LucideIcons.share2,
                              style: DsButtonStyle.outline,
                              size: DsButtonSize.sm,
                              expand: true,
                              onTap: _shareWithCrew,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _money(Pass p) {
    if (p.refundAmount != null) {
      return p.refundDone ? '${NytoFormat.inr(p.refundAmount!)} refunded' : '${NytoFormat.inr(p.refundAmount!)} refund on its way';
    }
    if (p.status == PassStatus.cancelled) return p.isFree ? 'No charge' : 'Not refunded';
    return p.isFree ? 'Free' : 'Paid ${NytoFormat.inr(p.paid)}';
  }
}

class _CodeBox extends StatelessWidget {
  const _CodeBox({required this.pass, required this.onManage});
  final Pass pass;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
    decoration: BoxDecoration(
      color: DsColors.canvas,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: DsColors.border),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text('ENTRY CODE', maxLines: 1, style: DsText.eyebrow.copyWith(fontSize: 10, color: DsColors.muted)),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  pass.code!,
                  style: DsText.label.copyWith(letterSpacing: 1.6, fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        DsButton(
          'QR pass',
          icon: LucideIcons.qrCode,
          style: DsButtonStyle.brand,
          size: DsButtonSize.sm,
          onTap: () => showPassQr(
            context,
            pass: EntryPass(code: pass.code!, seats: pass.seats, checkedIn: pass.checkedIn),
            title: pass.title,
            when: pass.startsAt,
          ),
        ),
        const SizedBox(width: 6),
        DsButton('Manage', style: DsButtonStyle.outline, size: DsButtonSize.sm, onTap: onManage),
      ],
    ),
  );
}

/// The ticket the host sent, one tap from full screen.
class _TicketStrip extends StatelessWidget {
  const _TicketStrip({required this.pass});
  final Pass pass;

  @override
  Widget build(BuildContext context) => NytoPressable(
    onTap: () => showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (_) => TicketViewer(bytes: passesRepository.ticket(pass.planId), title: pass.title),
    ),
    child: Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(color: DsColors.emeraldSoft, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          Icon(LucideIcons.ticketCheck, size: 18, color: DsColors.emeraldDeep),
          const SizedBox(width: 10),
          Expanded(child: Text('Your ticket is here', style: DsText.label.c(DsColors.emeraldDeep))),
          Text('View', style: DsText.labelSm.c(DsColors.emeraldDeep)),
          Icon(LucideIcons.chevronRight, size: 16, color: DsColors.emeraldDeep),
        ],
      ),
    ),
  );
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.pass});
  final Pass pass;

  @override
  Widget build(BuildContext context) {
    final (text, bg, fg) = switch (pass.status) {
      PassStatus.attended => ('Attended', DsColors.emeraldSoft, DsColors.emeraldDeep),
      PassStatus.noShow => ('Missed', DsColors.amberSoft, DsColors.amberDeep),
      PassStatus.cancelled => ('Cancelled', DsColors.cream, DsColors.muted),
      PassStatus.confirmed => ('Finished', DsColors.cream, DsColors.ink2),
    };
    return DsBadge(text, color: bg, fg: fg);
  }
}

class _HostedCard extends StatelessWidget {
  const _HostedCard({required this.plan});
  final HostedPlan plan;

  @override
  Widget build(BuildContext context) {
    final fill = plan.capacity == 0 ? 0.0 : (plan.sold / plan.capacity).clamp(0.0, 1.0);
    final ended = plan.phase == HostedPhase.ended;
    return Opacity(
      opacity: ended ? 0.72 : 1,
      child: DsCard(
        padding: const EdgeInsets.all(12),
        onTap: () => HostedPlanScreen.open(context, plan.planId),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(width: 60, height: 60, child: DsPhoto(plan.coverImageUrl, category: plan.category)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(plan.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.label),
                      ),
                      if (plan.phase == HostedPhase.live)
                        _PhaseChip('Live now', fg: DsColors.emeraldDeep, bg: DsColors.emeraldSoft, dot: true)
                      else if (ended)
                        _PhaseChip('Ended', fg: DsColors.muted, bg: DsColors.cream),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(ChatClock.plan(plan.startsAt), style: DsText.micro.c(DsColors.muted)),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(value: fill, minHeight: 6, color: DsColors.violet, backgroundColor: DsColors.violetSoft),
                  ),
                  const SizedBox(height: 4),
                  Text('${plan.sold} of ${plan.capacity} spots taken', style: DsText.micro.c(DsColors.violet)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhaseChip extends StatelessWidget {
  const _PhaseChip(this.label, {required this.fg, required this.bg, this.dot = false});
  final String label;
  final Color fg;
  final Color bg;
  final bool dot;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(left: 8),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(DsRadius.pill)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dot) ...[
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: DsColors.emerald, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
        ],
        Text(label, style: DsText.micro.c(fg)),
      ],
    ),
  );
}

// ── Manage ─────────────────────────────────────────────────────────────────

/// Shows the cancellation terms for this pass, exactly as the server will
/// apply them, and cancels on confirmation. Pops true once cancelled.
class ManagePassSheet extends StatefulWidget {
  const ManagePassSheet({super.key, required this.pass});
  final Pass pass;

  static Future<bool?> show(BuildContext context, Pass pass) => showDsSheet<bool>(
    context,
    title: 'Manage your spot',
    subtitle: pass.title,
    builder: (_) => ManagePassSheet(pass: pass),
  );

  @override
  State<ManagePassSheet> createState() => _ManagePassSheetState();
}

class _ManagePassSheetState extends State<ManagePassSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _cancel() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await passesRepository.cancel(widget.pass);
      HapticFeedback.mediumImpact();
      if (!mounted) return;
      final terms = widget.pass.cancel;
      final refund = terms?.refundAmount ?? 0;
      Navigator.of(context).pop(true);
      showDsToast(
        context,
        refund > 0 ? 'Cancelled · ${NytoFormat.inr(refund)} refund started' : 'Cancelled · your spot is released',
        icon: LucideIcons.circleCheck,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is ApiException ? e.message : 'Couldn’t cancel. Check your connection and try again.';
      });
    }
  }

  static String _clock(DateTime t) => ChatClock.plan(t);

  @override
  Widget build(BuildContext context) {
    final p = widget.pass;
    final t = p.cancel;
    final seatsNote = p.seats > 1 ? ' This cancels all ${p.seats} spots on this pass.' : '';

    final (Color bg, Color fg, IconData icon, String head, String body) = switch (t?.tier) {
      _ when p.isFree && (t?.allowed ?? false) => (
        DsColors.emeraldSoft,
        DsColors.emeraldDeep,
        LucideIcons.circleCheck,
        'Free plan, nothing to refund',
        'Cancelling frees your spot for someone else.$seatsNote',
      ),
      CancelTier.full => (
        DsColors.emeraldSoft,
        DsColors.emeraldDeep,
        LucideIcons.circleCheck,
        'Full refund: ${NytoFormat.inr(t!.refundAmount)}',
        'You’re more than 24 hours out. Cancel before ${_clock(t.fullRefundUntil)} for 100% back.$seatsNote',
      ),
      CancelTier.half => (
        DsColors.amberSoft,
        DsColors.amberDeep,
        LucideIcons.clock,
        'Half refund: ${NytoFormat.inr(t!.refundAmount)}',
        'It’s under 24 hours to go, so 50% comes back. Cancelling closes at ${_clock(t.cancelClosesAt)}.$seatsNote',
      ),
      _ => (
        DsColors.cream,
        DsColors.ink2,
        LucideIcons.lock,
        'Too close to cancel',
        'Plans can’t be cancelled in the last 3 hours. If something’s come up, message NYTO and we’ll help.',
      ),
    };
    final allowed = t?.allowed ?? false;
    final refund = t?.refundAmount ?? 0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: fg),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(head, style: DsText.bodyStrong.c(fg)),
                    const SizedBox(height: 4),
                    Text(body, style: DsText.caption.c(DsColors.ink2)),
                  ],
                ),
              ),
            ],
          ),
        ),
        // Free plans have nothing to refund, so the refund tiers would only confuse.
        if (!p.isFree) ...[const SizedBox(height: 12), const _PolicyTable()],
        if (_error != null) ...[const SizedBox(height: 12), Text(_error!, style: DsText.caption.c(DsColors.danger))],
        const SizedBox(height: 18),
        if (allowed) ...[
          DsButton(
            p.isFree || refund == 0 ? 'Cancel my spot' : 'Cancel & refund ${NytoFormat.inr(refund)}',
            style: DsButtonStyle.danger,
            expand: true,
            loading: _busy,
            onTap: _busy ? null : _cancel,
          ),
          const SizedBox(height: 10),
          DsButton('Keep my spot', style: DsButtonStyle.soft, expand: true, onTap: _busy ? null : () => Navigator.pop(context)),
        ] else ...[
          DsButton(
            'Message NYTO',
            icon: LucideIcons.messageCircle,
            expand: true,
            onTap: () {
              Navigator.pop(context);
              showOpenTicketSheet(context);
            },
          ),
        ],
      ],
    );
  }
}

class _PolicyTable extends StatelessWidget {
  const _PolicyTable();

  @override
  Widget build(BuildContext context) {
    Widget row(String when, String what, {bool last = false}) => Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 8),
      child: Row(
        children: [
          Expanded(child: Text(when, style: DsText.caption)),
          Text(what, style: DsText.micro.c(DsColors.ink)),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: DsColors.border),
      ),
      child: Column(
        children: [
          row('More than 24 hours before', '100% back'),
          row('3 to 24 hours before', '50% back'),
          row('Last 3 hours', 'No cancelling', last: true),
        ],
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => ListView.separated(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.all(16),
    itemCount: 3,
    separatorBuilder: (_, __) => const SizedBox(height: 14),
    itemBuilder: (_, __) => const DsCard(
      padding: EdgeInsets.zero,
      clip: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DsSkeleton(height: 120, radius: 0),
          Padding(
            padding: EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [DsSkeleton(height: 48, radius: 16), SizedBox(height: 12), DsSkeleton(width: 180, height: 12)],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Under an empty Upcoming: the next few plans in the city, one tap from
/// their page, so the tab never ends in a dead end.
class _SoonPicks extends StatefulWidget {
  const _SoonPicks();

  @override
  State<_SoonPicks> createState() => _SoonPicksState();
}

class _SoonPicksState extends State<_SoonPicks> {
  late final Future<List<PlanCard>> _picks = _load();

  Future<List<PlanCard>> _load() async {
    final feed = await exploreRepository.feed(city: LocationPrefs.launchCity);
    final now = DateTime.now();
    final seen = <String>{};
    return [
      for (final p in [if (feed.featured != null) feed.featured!, ...feed.forYou, ...feed.instant, ...feed.open])
        if (!p.hostedByMe && p.startsAt.isAfter(now) && p.spotsLeft > 0 && seen.add(p.id)) p,
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<PlanCard>>(
      future: _picks,
      builder: (context, snap) {
        final picks = (snap.data ?? const <PlanCard>[]).take(3).toList();
        if (picks.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 12),
              child: Text('Coming up you could join', style: DsText.title4),
            ),
            for (final p in picks) ...[
              _SoonRow(
                plan: p,
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PlanDetailScreen(plan: p))),
              ),
              const SizedBox(height: 10),
            ],
          ],
        );
      },
    );
  }
}

class _SoonRow extends StatelessWidget {
  const _SoonRow({required this.plan, required this.onTap});

  final PlanCard plan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '${plan.title}, ${ExploreFormat.when(plan.startsAt.toLocal())}',
      excludeSemantics: true,
      child: NytoPressable(
        onTap: onTap,
        child: DsCard(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(DsRadius.md),
                child: SizedBox(width: 60, height: 60, child: DsPhoto(plan.photo, category: plan.category)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(plan.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.headline.copyWith(fontSize: 15)),
                    const SizedBox(height: 3),
                    Text(ExploreFormat.when(plan.startsAt.toLocal()), style: DsText.caption),
                    const SizedBox(height: 2),
                    Text('${plan.area ?? plan.city} · ${ExploreFormat.price(plan)}', style: DsText.caption.copyWith(fontSize: 12)),
                  ],
                ),
              ),
              Icon(LucideIcons.chevronRight, size: 20, color: DsColors.faint),
            ],
          ),
        ),
      ),
    );
  }
}
