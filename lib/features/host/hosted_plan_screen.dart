import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/media/photo_upload.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/features/chats/data/chats_models.dart';
import 'package:nyto_app/features/chats/group_chat_screen.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/explore/explore_format.dart';
import 'package:nyto_app/features/host/data/host_models.dart';
import 'package:nyto_app/features/spares/spare_screen.dart' show TicketViewer;
import 'package:share_plus/share_plus.dart';

/// A plan you host: who is coming, the door (scan, type or tap to check
/// guests in), the group chat, and cancelling.
class HostedPlanScreen extends StatefulWidget {
  const HostedPlanScreen({super.key, required this.planId, this.repository});

  final String planId;
  final HostRepository? repository;

  static Future<void> open(BuildContext context, String planId) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => HostedPlanScreen(planId: planId)));

  @override
  State<HostedPlanScreen> createState() => _HostedPlanScreenState();
}

class _HostedPlanScreenState extends State<HostedPlanScreen> {
  late final HostRepository _repo = widget.repository ?? hostRepository;
  HostedPlanDetail? _plan;
  Object? _error;
  final _busy = <String>{};
  bool _cancelling = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final plan = await _repo.plan(widget.planId);
      if (mounted) {
        setState(() {
          _plan = plan;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  String _message(Object e, String fallback) => e is ApiException ? e.message : fallback;

  /// Marks a guest checked in locally after the server confirms it.
  void _markIn(String registrationId) {
    final p = _plan;
    if (p != null) setState(() => _plan = p.withCheckedIn(registrationId));
  }

  Future<void> _checkInGuest(HostGuest g) async {
    if (_busy.contains(g.registrationId)) return;
    setState(() => _busy.add(g.registrationId));
    try {
      await _repo.checkIn(widget.planId, registrationId: g.registrationId);
      HapticFeedback.mediumImpact();
      _markIn(g.registrationId);
      if (mounted) showDsToast(context, '${g.firstName} checked in', icon: LucideIcons.circleCheck);
    } catch (e) {
      if (mounted) showDsToast(context, _message(e, 'Couldn’t check in. Try again.'), icon: LucideIcons.circleAlert);
    } finally {
      if (mounted) setState(() => _busy.remove(g.registrationId));
    }
  }

  /// Sends one guest their ticket: photograph it or pick the screenshot, and
  /// it lands in that guest's pass only.
  Future<void> _sendTicket(HostGuest g) async {
    if (_busy.contains(g.registrationId)) return;
    final pick = await showDsSheet<String>(
      context,
      title: g.ticketSent ? '${g.firstName}’s ticket' : 'Send ${g.firstName} their ticket',
      subtitle: g.ticketSent
          ? 'Sent. It’s in ${g.firstName}’s pass. Send a new one to replace it.'
          : 'Only ${g.firstName} sees it, in their pass. The group chat just gets a note that it’s arrived.',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (g.ticketSent) ...[
            DsButton(
              'View what you sent',
              icon: LucideIcons.eye,
              style: DsButtonStyle.soft,
              expand: true,
              onTap: () => Navigator.pop(ctx, 'view'),
            ),
            const SizedBox(height: 10),
          ],
          DsButton(
            g.ticketSent ? 'Choose a new screenshot' : 'Choose a screenshot',
            icon: LucideIcons.image,
            expand: true,
            onTap: () => Navigator.pop(ctx, 'gallery'),
          ),
          const SizedBox(height: 10),
          DsButton(
            'Take a photo',
            icon: LucideIcons.camera,
            style: DsButtonStyle.outline,
            expand: true,
            onTap: () => Navigator.pop(ctx, 'camera'),
          ),
        ],
      ),
    );
    if (pick == null || !mounted) return;
    if (pick == 'view') {
      await showDialog<void>(
        context: context,
        barrierColor: Colors.black87,
        builder: (_) => TicketViewer(bytes: _repo.sentTicket(widget.planId, g.registrationId), title: '${g.firstName}’s ticket'),
      );
      return;
    }
    setState(() => _busy.add(g.registrationId));
    try {
      final media = await PhotoUpload.pick(source: pick == 'camera' ? ImageSource.camera : ImageSource.gallery, maxSide: 2000);
      if (media == null) return;
      await _repo.sendTicket(widget.planId, registrationId: g.registrationId, media: media);
      HapticFeedback.mediumImpact();
      final p = _plan;
      if (mounted && p != null) setState(() => _plan = p.withTicketSent(g.registrationId));
      if (mounted) showDsToast(context, 'Ticket sent to ${g.firstName}', icon: LucideIcons.circleCheck);
    } catch (e) {
      if (mounted) showDsToast(context, _message(e, 'Couldn’t send the ticket. Try again.'), icon: LucideIcons.circleAlert);
    } finally {
      if (mounted) setState(() => _busy.remove(g.registrationId));
    }
  }

  Future<void> _checkInCode(String code) async {
    try {
      final r = await _repo.checkIn(widget.planId, code: code);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      _markIn(r.registrationId);
      final friends = r.seats - 1;
      final who = friends == 0 ? r.firstName : '${r.firstName} and $friends ${friends == 1 ? 'friend' : 'friends'}';
      showDsToast(
        context,
        r.alreadyCheckedIn ? '$who already checked in' : '$who checked in',
        icon: r.alreadyCheckedIn ? LucideIcons.info : LucideIcons.circleCheck,
      );
    } catch (e) {
      HapticFeedback.heavyImpact();
      if (mounted) showDsToast(context, _message(e, 'Couldn’t check that pass.'), icon: LucideIcons.circleAlert);
    }
  }

  Future<void> _scan() async {
    final code = await Navigator.of(context).push<String>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const _PassScanner()));
    if (code != null && mounted) await _checkInCode(code);
  }

  Future<void> _typeCode() async {
    final code = await showDsSheet<String>(
      context,
      title: 'Enter a pass code',
      subtitle: 'The 8 letters under the guest’s QR code.',
      builder: (_) => const _CodeEntry(),
    );
    if (code != null && mounted) await _checkInCode(code);
  }

  Future<void> _cancel() async {
    final sure = await showDsSheet<bool>(
      context,
      title: 'Cancel this plan?',
      subtitle: 'It comes off Explore straight away and everyone who joined sees it as cancelled.',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DsButton('Cancel plan', style: DsButtonStyle.danger, expand: true, onTap: () => Navigator.pop(ctx, true)),
          const SizedBox(height: 10),
          DsButton('Keep it', style: DsButtonStyle.outline, expand: true, onTap: () => Navigator.pop(ctx, false)),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _cancelling = true);
    try {
      await _repo.cancel(widget.planId);
      if (!mounted) return;
      showDsToast(context, 'Plan cancelled', icon: LucideIcons.calendarX);
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showDsToast(context, _message(e, 'Couldn’t cancel. Try again.'), icon: LucideIcons.circleAlert);
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _plan;
    return Theme(
      data: DsTheme.of(Theme.of(context)),
      child: Scaffold(
        backgroundColor: DsColors.canvas,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              DsTopBar(title: 'Manage plan', onBack: () => Navigator.of(context).maybePop()),
              Expanded(
                child: p == null
                    ? (_error == null
                          ? const Center(child: CircularProgressIndicator(color: DsColors.terracotta))
                          : Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(_message(_error!, 'Couldn’t load this plan.'), style: DsText.callout),
                                  const SizedBox(height: 12),
                                  DsButton('Try again', style: DsButtonStyle.outline, size: DsButtonSize.md, onTap: _load),
                                ],
                              ),
                            ))
                    : RefreshIndicator(
                        color: DsColors.terracotta,
                        onRefresh: _load,
                        child: ListView(padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 8, DsSpace.gutter, 32), children: _content(p)),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _share(HostedPlanDetail p) {
    final where = [p.venueName, p.area].whereType<String>().where((s) => s.isNotEmpty).join(', ');
    final line = [p.row.title, ExploreFormat.when(p.row.startsAt), if (where.isNotEmpty) where].join(' · ');
    SharePlus.instance.share(ShareParams(text: '$line\nJoin me on NYTO.'));
  }

  List<Widget> _content(HostedPlanDetail p) {
    final row = p.row;
    final category = DsCategory.parse(row.category);
    final upcoming = row.startsAt.isAfter(DateTime.now());
    return [
      DsCard(
        padding: EdgeInsets.zero,
        clip: true,
        child: Row(
          children: [
            SizedBox(width: 96, height: 104, child: DsPhoto(row.coverImageUrl ?? category.fallbackPhoto, category: category)),
            const SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(ExploreFormat.when(row.startsAt), style: DsText.micro.c(category.text)),
                    const SizedBox(height: 4),
                    Text(row.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: DsText.label),
                    const SizedBox(height: 4),
                    Text(NytoFormat.venueArea(p.venueName, p.area), maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.caption),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
        ),
      ),
      const SizedBox(height: 14),
      if (p.cancelled)
        const _Banner(icon: LucideIcons.calendarX, color: DsColors.danger, text: 'You cancelled this plan.')
      else ...[
        _Stats(sold: row.sold, capacity: row.capacity, checkedIn: row.checkedIn, minGuests: p.minGuests, started: !upcoming),
        const SizedBox(height: 14),
        _Door(state: row.door, onScan: _scan, onType: _typeCode),
      ],
      const SizedBox(height: 24),
      Text('WHO’S COMING', style: DsText.eyebrow.c(DsColors.muted)),
      const SizedBox(height: 10),
      if (p.guests.isEmpty)
        DsCard(
          padding: const EdgeInsets.all(18),
          child: Text(
            upcoming ? 'No one yet. Your plan is on Explore; share it to fill it faster.' : 'No one joined this plan.',
            style: DsText.callout,
          ),
        )
      else
        for (final g in p.guests)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _GuestRow(
              guest: g,
              canCheckIn: !p.cancelled && row.door == DoorState.open,
              canSendTicket: !p.cancelled && row.door != DoorState.closed,
              busy: _busy.contains(g.registrationId),
              onCheckIn: () => _checkInGuest(g),
              onTicket: () => _sendTicket(g),
            ),
          ),
      const SizedBox(height: 20),
      if (upcoming && !p.cancelled) ...[
        DsButton('Share plan', icon: LucideIcons.share2, style: DsButtonStyle.brand, expand: true, onTap: () => _share(p)),
        const SizedBox(height: 10),
      ],
      DsButton(
        'Open group chat',
        icon: LucideIcons.messageCircle,
        style: DsButtonStyle.ink,
        expand: true,
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => GroupChatScreen(ref: GroupRef(GroupKind.meetup, widget.planId)))),
      ),
      if (upcoming && !p.cancelled) ...[
        const SizedBox(height: 10),
        DsButton('Cancel plan', style: DsButtonStyle.outline, expand: true, loading: _cancelling, onTap: _cancelling ? null : _cancel),
      ],
    ];
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.sold, required this.capacity, required this.checkedIn, required this.minGuests, this.started = false});

  final int sold;
  final bool started;
  final int capacity;
  final int checkedIn;
  final int minGuests;

  @override
  Widget build(BuildContext context) {
    final confirmed = sold >= minGuests;
    return DsCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _Figure(value: '$sold/$capacity', label: 'spots taken'),
              ),
              Expanded(
                child: _Figure(value: '$checkedIn', label: 'checked in'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: capacity == 0 ? 0 : sold / capacity,
              minHeight: 6,
              backgroundColor: DsColors.border,
              valueColor: AlwaysStoppedAnimation(confirmed ? DsColors.emerald : DsColors.amber),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            confirmed
                ? 'Happening: the minimum of $minGuests is met.'
                : started
                ? (sold == 0 ? 'No one booked this one.' : 'Started below the minimum of $minGuests.')
                : '${minGuests - sold} more to confirm it goes ahead.',
            style: DsText.caption.c(confirmed ? DsColors.emeraldDeep : DsColors.amberDeep),
          ),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(value, style: DsText.figure),
      Text(label, style: DsText.caption),
    ],
  );
}

class _Door extends StatelessWidget {
  const _Door({required this.state, required this.onScan, required this.onType});

  final DoorState state;
  final VoidCallback onScan;
  final VoidCallback onType;

  @override
  Widget build(BuildContext context) {
    return switch (state) {
      DoorState.notYet => _Banner(
        icon: LucideIcons.doorClosed,
        color: DsColors.muted,
        text: 'Door check-in opens 2 hours before the start.',
      ),
      DoorState.closed => _Banner(icon: LucideIcons.doorClosed, color: DsColors.muted, text: 'Door check-in has closed.'),
      DoorState.open => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: DsColors.panel, borderRadius: BorderRadius.circular(DsRadius.lg)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(LucideIcons.scanLine, color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Text('DOOR CHECK-IN IS OPEN', style: DsText.eyebrow.c(Colors.white)),
              ],
            ),
            const SizedBox(height: 6),
            Text('Scan each guest’s QR pass. Checking in counts toward their outing streak.', style: DsText.caption.c(Colors.white70)),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: DsButton('Scan pass', style: DsButtonStyle.brand, size: DsButtonSize.md, icon: LucideIcons.qrCode, onTap: onScan),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DsButton('Type code', style: DsButtonStyle.soft, size: DsButtonSize.md, icon: LucideIcons.keyboard, onTap: onType),
                ),
              ],
            ),
          ],
        ),
      ),
    };
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: DsColors.cream, borderRadius: BorderRadius.circular(DsRadius.md)),
    child: Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: DsText.callout.c(DsColors.ink2))),
      ],
    ),
  );
}

class _GuestRow extends StatelessWidget {
  const _GuestRow({
    required this.guest,
    required this.canCheckIn,
    required this.canSendTicket,
    required this.busy,
    required this.onCheckIn,
    required this.onTicket,
  });

  final HostGuest guest;
  final bool canCheckIn;
  final bool canSendTicket;
  final bool busy;
  final VoidCallback onCheckIn;
  final VoidCallback onTicket;

  @override
  Widget build(BuildContext context) {
    final g = guest;
    return DsCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: DsColors.violetSoft,
            child: Text(g.firstName.isEmpty ? '?' : g.firstName.characters.first.toUpperCase(), style: DsText.label.c(DsColors.violet)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(g.firstName, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.label),
                    ),
                    if (g.verified) ...[const SizedBox(width: 4), const Icon(LucideIcons.badgeCheck, size: 15, color: DsColors.cobalt)],
                  ],
                ),
                Row(
                  children: [
                    Text(g.seats == 1 ? '1 spot' : '${g.seats} spots', style: DsText.caption),
                    if (g.ticketSent) ...[
                      Text('  ·  ', style: DsText.caption),
                      Icon(LucideIcons.ticketCheck, size: 13, color: DsColors.emeraldDeep),
                      const SizedBox(width: 3),
                      Text('Ticket sent', style: DsText.caption.c(DsColors.emeraldDeep)),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (canSendTicket && g.ticketSent)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: DsIconButton(LucideIcons.ticketCheck, tooltip: '${g.firstName}’s ticket', onTap: busy ? null : onTicket),
            )
          else if (canSendTicket)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: DsButton(
                'Send ticket',
                icon: LucideIcons.ticket,
                style: DsButtonStyle.outline,
                size: DsButtonSize.sm,
                onTap: busy ? null : onTicket,
              ),
            ),
          if (g.checkedIn)
            DsBadge.soft('Checked in', color: DsColors.emeraldSoft, fg: DsColors.emeraldDeep, icon: LucideIcons.check)
          else if (canCheckIn)
            DsButton('Check in', size: DsButtonSize.sm, loading: busy, onTap: busy ? null : onCheckIn),
        ],
      ),
    );
  }
}

class _CodeEntry extends StatefulWidget {
  const _CodeEntry();

  @override
  State<_CodeEntry> createState() => _CodeEntryState();
}

class _CodeEntryState extends State<_CodeEntry> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _submit() {
    final code = _c.text.trim();
    if (code.length >= 4) Navigator.pop(context, code);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _c,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          textAlign: TextAlign.center,
          style: DsText.title3.copyWith(letterSpacing: 4),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')), LengthLimitingTextInputFormatter(12)],
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            hintText: 'BC6Z8JTJ',
            hintStyle: DsText.title3.c(DsColors.faint).copyWith(letterSpacing: 4),
            filled: true,
            fillColor: DsColors.card,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(DsRadius.md),
              borderSide: BorderSide(color: DsColors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(DsRadius.md),
              borderSide: const BorderSide(color: DsColors.terracotta, width: 1.5),
            ),
          ),
        ),
        const SizedBox(height: 14),
        ListenableBuilder(
          listenable: _c,
          builder: (_, __) =>
              DsButton('Check in', style: DsButtonStyle.brand, expand: true, onTap: _c.text.trim().length >= 4 ? _submit : null),
        ),
      ],
    );
  }
}

/// Full-screen camera that pops with the first pass code it reads.
class _PassScanner extends StatefulWidget {
  const _PassScanner();

  @override
  State<_PassScanner> createState() => _PassScannerState();
}

class _PassScannerState extends State<_PassScanner> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    final value = capture.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
    if (value == null || value.trim().isEmpty) return;
    _done = true;
    Navigator.of(context).pop(value.trim());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  error.errorCode == MobileScannerErrorCode.permissionDenied
                      ? 'Allow camera access in Settings to scan passes, or type the code instead.'
                      : 'The camera isn’t available. Type the code instead.',
                  textAlign: TextAlign.center,
                  style: DsText.callout.c(Colors.white),
                ),
              ),
            ),
          ),
          Center(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 3),
                borderRadius: BorderRadius.circular(DsRadius.lg),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Close',
                        icon: const Icon(LucideIcons.x, color: Colors.white),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Torch',
                        icon: const Icon(LucideIcons.flashlight, color: Colors.white),
                        onPressed: _controller.toggleTorch,
                      ),
                    ],
                  ),
                  const Spacer(),
                  Text('Point at the guest’s QR pass', style: DsText.label.c(Colors.white)),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
