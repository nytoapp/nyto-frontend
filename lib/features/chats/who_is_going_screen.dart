import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/features/onboarding/interest_bubbles.dart' show interestById;
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/features/chat/chat_ui.dart' show reportChatUser;
import 'package:nyto_app/features/chats/data/chats_models.dart';
import 'package:nyto_app/features/chats/data/chats_repository.dart';
import 'package:nyto_app/features/chats/private_chat_screen.dart';
import 'package:nyto_app/features/chats/widgets/chat_kit.dart';

/// Everyone confirmed on the plan, with a consent-first "Say hi" for each.
/// Pops with the updated [GroupDetail] so the chat keeps the new hi states.
class WhoIsGoingScreen extends StatefulWidget {
  const WhoIsGoingScreen({super.key, required this.detail});

  final GroupDetail detail;

  static Future<GroupDetail?> open(BuildContext context, GroupDetail detail) =>
      Navigator.of(context).push<GroupDetail>(MaterialPageRoute(builder: (_) => WhoIsGoingScreen(detail: detail)));

  @override
  State<WhoIsGoingScreen> createState() => _WhoIsGoingScreenState();
}

class _WhoIsGoingScreenState extends State<WhoIsGoingScreen> {
  late GroupDetail _detail = widget.detail;
  final Set<String> _busy = {};

  GroupRef get _origin => _detail.summary.ref;

  Future<void> _sayHi(RosterMember m) async {
    final note = await SayHiSheet.show(context, member: m, planTitle: _detail.summary.title);
    if (note == null || !mounted) return;
    await _send(m, note: note);
  }

  Future<void> _send(RosterMember m, {String? note}) async {
    setState(() => _busy.add(m.id));
    try {
      final r = await chatsRepository.sayHi(userId: m.id, origin: _origin, note: note);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() => _detail = _detail.withMember(m.withHi(r.hi, threadId: r.thread.id)));
      if (r.hi == HiState.connected) {
        showDsToast(context, 'You and ${m.firstName} are connected', icon: LucideIcons.sparkles);
        await PrivateChatScreen.open(context, r.thread);
      } else {
        showDsToast(context, 'Hi sent to ${m.firstName}', icon: LucideIcons.send);
      }
    } catch (e) {
      if (mounted) {
        showDsToast(context, e is ApiException ? e.message : 'Couldn’t send. Try again.', icon: LucideIcons.circleAlert);
      }
    } finally {
      if (mounted) setState(() => _busy.remove(m.id));
    }
  }

  Future<void> _message(RosterMember m) async {
    final id = m.threadId;
    if (id == null) return;
    await PrivateChatScreen.openById(context, id);
  }

  Future<void> _safety(RosterMember m) async {
    final choice = await showDsSheet<String>(
      context,
      title: m.firstName,
      subtitle: 'They won’t be told about either of these.',
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DsButton(
            'Report ${m.firstName}',
            icon: LucideIcons.flag,
            style: DsButtonStyle.outline,
            onTap: () => Navigator.pop(ctx, 'report'),
          ),
          const SizedBox(height: 10),
          DsButton('Block ${m.firstName}', icon: LucideIcons.ban, style: DsButtonStyle.danger, onTap: () => Navigator.pop(ctx, 'block')),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'report') {
      await reportChatUser(context, userId: m.id, name: m.firstName, where: _detail.summary.title);
      return;
    }
    try {
      await chatsRepository.block(m.id);
      if (!mounted) return;
      setState(() {
        _detail = GroupDetail(
          summary: _detail.summary,
          pass: _detail.pass,
          roster: _detail.roster.where((x) => x.id != m.id).toList(),
          openSpots: _detail.openSpots,
          isPrivate: _detail.isPrivate,
          icebreaker: _detail.icebreaker,
          match: _detail.match,
        );
      });
      showDsToast(context, '${m.firstName} is blocked', icon: LucideIcons.ban);
    } catch (e) {
      if (mounted) showDsToast(context, e is ApiException ? e.message : 'Couldn’t block. Try again.', icon: LucideIcons.circleAlert);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    final count = d.peopleCount;
    return PopScope<GroupDetail>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_detail);
      },
      child: Theme(
        data: DsTheme.of(Theme.of(context)),
        child: Scaffold(
          backgroundColor: DsColors.canvas,
          body: Column(
            children: [
              DsTopBar(
                titleWidget: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Who’s going', style: DsText.title4),
                    Text(
                      '$count ${count == 1 ? 'person' : 'people'} · ${d.summary.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DsText.micro.c(DsColors.muted),
                    ),
                  ],
                ),
                onBack: () => Navigator.of(context).pop(_detail),
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, 24 + MediaQuery.paddingOf(context).bottom),
                  children: [
                    const _ConsentNote(),
                    const SizedBox(height: 12),
                    for (final m in d.roster) ...[
                      _MemberRow(
                        member: m,
                        mine: d.roster.where((r) => r.isYou).firstOrNull?.interests ?? const [],
                        busy: _busy.contains(m.id),
                        canSayHi: true,
                        onSayHi: () => _sayHi(m),
                        onSayHiBack: () => _send(m),
                        onMessage: () => _message(m),
                        onMore: m.isYou ? null : () => _safety(m),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (d.isPrivate)
                      const _SpotsRow(
                        icon: LucideIcons.lock,
                        title: 'Private group',
                        body: 'Your group closed the remaining spots. No one else will join.',
                      )
                    else if (d.openSpots > 0)
                      _SpotsRow(
                        icon: LucideIcons.userPlus,
                        title: d.openSpots == 1 ? '1 spot still open' : '${d.openSpots} spots still open',
                        body: 'New people appear here as they book.',
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConsentNote extends StatelessWidget {
  const _ConsentNote();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: DsColors.violetSoft, borderRadius: BorderRadius.circular(16)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(LucideIcons.shieldCheck, size: 18, color: DsColors.violet),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'Say hi sends one short note. You can only chat privately once they say yes, and ignoring is never shown.',
            style: DsText.caption.c(DsColors.ink2),
          ),
        ),
      ],
    ),
  );
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.member,
    required this.mine,
    required this.busy,
    required this.canSayHi,
    required this.onSayHi,
    required this.onSayHiBack,
    required this.onMessage,
    required this.onMore,
  });

  final RosterMember member;

  /// The viewer's own interests: shared ones lead and glow.
  final List<String> mine;
  final bool busy;
  final bool canSayHi;
  final VoidCallback onSayHi;
  final VoidCallback onSayHiBack;
  final VoidCallback onMessage;
  final VoidCallback? onMore;

  /// Up to four interests, the ones you share first ("In common").
  List<Widget> _vibe(RosterMember m) {
    if (m.isYou) return const [];
    final shared = m.interests.where(mine.contains).toList();
    final rest = m.interests.where((i) => !mine.contains(i));
    final ordered = [...shared, ...rest].take(4);
    return [
      for (final id in ordered)
        if (interestById(id) case final info?) _VibeChip(emoji: info.emoji, label: info.label, shared: shared.contains(id)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final m = member;
    return DsCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PersonAvatar(initial: m.initial, seed: m.id, size: 44, you: m.isYou),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        m.isYou ? '${m.firstName} (You)' : m.firstName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DsText.label,
                      ),
                    ),
                    if (m.verified) ...[const SizedBox(width: 4), const VerifiedTick()],
                    if (m.isHost) ...[const SizedBox(width: 6), DsBadge('Host', color: DsColors.ink)],
                  ],
                ),
                if (m.fromLine case final line?) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(LucideIcons.mapPin, size: 13, color: DsColors.muted),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.caption),
                      ),
                    ],
                  ),
                ],
                if (m.chip != null || m.guests > 0) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (m.chip != null) _Chip(m.chip!),
                      if (m.guests > 0) _Chip(m.guests == 1 ? '+1 friend' : '+${m.guests} friends'),
                    ],
                  ),
                ],
                if (m.oneLiner != null) ...[
                  const SizedBox(height: 6),
                  Text(m.oneLiner!, maxLines: 2, overflow: TextOverflow.ellipsis, style: DsText.caption.c(DsColors.ink2)),
                ],
                if (_vibe(m) case final vibe when vibe.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(spacing: 6, runSpacing: 6, children: vibe),
                ],
                if (!m.isYou) ...[
                  const SizedBox(height: 10),
                  _HiAction(member: m, busy: busy, onSayHi: onSayHi, onSayHiBack: onSayHiBack, onMessage: onMessage),
                ],
              ],
            ),
          ),
          if (onMore != null)
            DsIconButton(LucideIcons.ellipsisVertical, filled: false, size: 34, tooltip: 'Report or block', onTap: onMore)
          else
            const SizedBox(width: 6),
        ],
      ),
    );
  }
}

class _HiAction extends StatelessWidget {
  const _HiAction({required this.member, required this.busy, required this.onSayHi, required this.onSayHiBack, required this.onMessage});

  final RosterMember member;
  final bool busy;
  final VoidCallback onSayHi;
  final VoidCallback onSayHiBack;
  final VoidCallback onMessage;

  @override
  Widget build(BuildContext context) {
    final (label, icon, bg, fg, onTap) = switch (member.hi) {
      HiState.none => ('Say hi', LucideIcons.hand, DsColors.violetSoft, DsColors.violet, onSayHi),
      HiState.sent => ('Hi sent', LucideIcons.check, DsColors.cream, DsColors.muted, null),
      HiState.received => (
        '${member.firstName} said hi · Say hi back',
        LucideIcons.hand,
        DsColors.emeraldSoft,
        DsColors.emeraldDeep,
        onSayHiBack,
      ),
      HiState.connected => ('Message', LucideIcons.messageCircle, DsColors.emeraldSoft, DsColors.emeraldDeep, onMessage),
    };
    return Semantics(
      button: onTap != null,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: bg,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: busy || onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap();
                },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (busy)
                  SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
                else
                  Icon(icon, size: 14, color: fg),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DsText.micro.copyWith(color: fg, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(color: DsColors.cream, borderRadius: BorderRadius.circular(999)),
    child: Text(text, style: DsText.micro.c(DsColors.muted)),
  );
}

class _SpotsRow extends StatelessWidget {
  const _SpotsRow({required this.icon, required this.title, required this.body});
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(DsRadius.lg),
      border: Border.all(color: DsColors.borderStrong),
    ),
    child: Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: DsColors.cream, shape: BoxShape.circle),
          child: Icon(icon, size: 18, color: DsColors.muted),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: DsText.labelSm),
              const SizedBox(height: 2),
              Text(body, style: DsText.caption),
            ],
          ),
        ),
      ],
    ),
  );
}

// ── Say hi sheet ───────────────────────────────────────────────────────────

/// Writes the one note a hello carries. Pops with the note ('' for a plain
/// wave) or null when cancelled.
class SayHiSheet extends StatefulWidget {
  const SayHiSheet({super.key, required this.member, required this.planTitle});

  final RosterMember member;
  final String planTitle;

  static Future<String?> show(BuildContext context, {required RosterMember member, required String planTitle}) => showDsSheet<String>(
    context,
    title: 'Say hi to ${member.firstName}',
    subtitle: 'One note. They choose whether to reply.',
    builder: (_) => SayHiSheet(member: member, planTitle: planTitle),
  );

  @override
  State<SayHiSheet> createState() => _SayHiSheetState();
}

class _SayHiSheetState extends State<SayHiSheet> {
  static const _max = 280;
  final _text = TextEditingController();

  List<String> get _ideas => [
    'Hey ${widget.member.firstName}! Looking forward to ${widget.planTitle} 👋',
    'Hi! First time at one of these?',
    if (widget.member.oneLiner != null) 'Loved your line: “${widget.member.oneLiner}” 😄',
  ];

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final idea in _ideas)
              ActionChip(
                label: Text(idea, maxLines: 1, overflow: TextOverflow.ellipsis),
                labelStyle: DsText.micro.c(DsColors.ink2),
                backgroundColor: DsColors.card,
                side: BorderSide(color: DsColors.border),
                shape: const StadiumBorder(),
                onPressed: () {
                  HapticFeedback.selectionClick();
                  _text.text = idea.length > _max ? idea.substring(0, _max) : idea;
                  _text.selection = TextSelection.collapsed(offset: _text.text.length);
                },
              ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          decoration: BoxDecoration(
            color: DsColors.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: DsColors.border),
          ),
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
          child: TextField(
            controller: _text,
            autofocus: true,
            minLines: 2,
            maxLines: 4,
            maxLength: _max,
            textCapitalization: TextCapitalization.sentences,
            style: DsText.body.copyWith(color: DsColors.ink),
            decoration: InputDecoration(
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              hintText: 'Write a short hello (optional)',
              hintStyle: DsText.body.copyWith(color: DsColors.faint),
            ),
          ),
        ),
        const SizedBox(height: 14),
        DsButton(
          'Send hi',
          icon: LucideIcons.send,
          style: DsButtonStyle.brand,
          expand: true,
          onTap: () => Navigator.of(context).pop(_text.text.trim()),
        ),
      ],
    );
  }
}

/// One interest on a guest's card; shared ones are tinted coral with a tick.
class _VibeChip extends StatelessWidget {
  const _VibeChip({required this.emoji, required this.label, required this.shared});

  final String emoji;
  final String label;
  final bool shared;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 5, 10, 5),
      decoration: BoxDecoration(
        color: shared ? DsColors.terracotta.withValues(alpha: 0.12) : DsColors.cream,
        borderRadius: BorderRadius.circular(DsRadius.pill),
        border: Border.all(color: shared ? DsColors.terracotta.withValues(alpha: 0.45) : Colors.transparent),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(emoji, style: const TextStyle(fontSize: 13)),
          const SizedBox(width: 5),
          Text(label, style: DsText.micro.c(shared ? DsColors.terracotta : DsColors.ink2)),
          if (shared) ...[const SizedBox(width: 4), const Icon(LucideIcons.check, size: 12, color: DsColors.terracotta)],
        ],
      ),
    );
  }
}
