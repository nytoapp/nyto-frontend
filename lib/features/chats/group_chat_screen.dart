import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/features/chats/data/chats_models.dart';
import 'package:nyto_app/features/chats/data/chats_repository.dart';
import 'package:nyto_app/features/chats/data/conversation_controller.dart';
import 'package:nyto_app/features/chats/who_is_going_screen.dart';
import 'package:nyto_app/features/chats/widgets/chat_kit.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// A plan's group chat: entry pass, match & icebreaker, messages, and the
/// way into "Who's going".
class GroupChatScreen extends StatefulWidget {
  const GroupChatScreen({super.key, required this.ref, this.preview});

  final GroupRef ref;

  /// What the list already knows, so the header paints at once.
  final GroupSummary? preview;

  static Future<void> open(BuildContext context, GroupSummary group) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => GroupChatScreen(ref: group.ref, preview: group),
    ),
  );

  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen> {
  late final ConversationController _chat = ConversationController(channel: GroupChannel(widget.ref), myId: '');
  GroupDetail? _detail;
  String? _detailError;

  @override
  void initState() {
    super.initState();
    _chat.addListener(_onChat);
    _boot();
  }

  @override
  void dispose() {
    _chat.removeListener(_onChat);
    _chat.dispose();
    super.dispose();
  }

  void _onChat() {
    if (mounted) setState(() {});
    final err = _chat.takeSendError();
    if (err != null && mounted) showDsToast(context, err, icon: LucideIcons.circleAlert);
  }

  /// The roster names "you", so it loads before messages are drawn as mine
  /// or theirs.
  Future<void> _boot() async {
    await _loadDetail();
    if (!mounted) return;
    await _chat.start();
  }

  Future<void> _loadDetail() async {
    try {
      final d = await chatsRepository.group(widget.ref);
      if (!mounted) return;
      _chat.myId = d.me?.id ?? '';
      setState(() {
        _detail = d;
        _detailError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _detailError = e is ApiException ? e.message : 'Couldn’t open this chat. Check your connection.');
    }
  }

  Future<void> _openRoster() async {
    final d = _detail;
    if (d == null) return;
    HapticFeedback.selectionClick();
    final updated = await WhoIsGoingScreen.open(context, d);
    if (updated != null && mounted) setState(() => _detail = updated);
  }

  String get _title => _detail?.summary.title ?? widget.preview?.title ?? 'Group chat';

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    final summary = d?.summary ?? widget.preview;
    // People, not bookings: someone who booked a Duo brings a friend.
    final count = d == null ? widget.preview?.memberCount ?? 0 : d.peopleCount;

    return Theme(
      data: DsTheme.of(Theme.of(context)),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: DsSystemUi.onLight,
        child: Scaffold(
          backgroundColor: DsColors.canvas,
          body: Column(
            children: [
              _Header(
                title: _title,
                subtitle: count > 0 ? '$count going · Tap to see who’s going' : 'Tap to see who’s going',
                coverUrl: summary?.coverImageUrl,
                category: summary?.category ?? DsCategory.dining,
                onRoster: d == null ? null : _openRoster,
              ),
              if (d?.pass != null) _PassStrip(pass: d!.pass!, title: _title, when: d.summary.startsAt),
              Expanded(child: _body()),
              if (d != null || _detailError == null)
                ChatComposer(
                  hint: 'Message your group…',
                  closedNotice: summary != null && !summary.window.canSend
                      ? (summary.window.cancelled
                            ? 'This plan was cancelled, so the chat is closed. Any payment is refunded in full.'
                            : 'This chat closed after the plan. Your private chats stay open.')
                      : (d == null ? 'Opening chat…' : null),
                  onSend: (text) => _chat.send(text),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body() {
    final err = _detailError ?? (_chat.messages.isEmpty ? _chat.error : null);
    if (err != null) {
      return ChatsEmpty(
        icon: LucideIcons.wifiOff,
        title: 'This chat didn’t open',
        body: err,
        action: DsButton(
          'Try again',
          size: DsButtonSize.md,
          onTap: () {
            setState(() => _detailError = null);
            _boot();
          },
        ),
      );
    }
    if (_detail == null || _chat.loading) {
      return const Center(
        child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.4, color: DsColors.terracotta)),
      );
    }
    final d = _detail!;
    return ChatMessageView(
      messages: _chat.messages,
      isMine: _chat.isMine,
      onRetry: (m) => _chat.send(m.body, retry: m),
      onDiscard: _chat.discard,
      onLoadOlder: _chat.hasMore ? _chat.loadOlder : null,
      loadingOlder: _chat.loadingOlder,
      header: _MatchCard(detail: d, onAsk: d.summary.window.canSend ? () => _chat.send(d.icebreaker) : null, onRoster: _openRoster),
      empty: Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Text('No messages yet. Break the ice!', textAlign: TextAlign.center, style: DsText.caption),
      ),
    );
  }
}

// ── Header ─────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.subtitle, required this.coverUrl, required this.category, required this.onRoster});

  final String title;
  final String subtitle;
  final String? coverUrl;
  final DsCategory category;
  final VoidCallback? onRoster;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(8, MediaQuery.paddingOf(context).top + 6, 8, 8),
      decoration: const BoxDecoration(
        color: DsColors.card,
        border: Border(bottom: BorderSide(color: DsColors.border)),
      ),
      child: Row(
        children: [
          DsIconButton(LucideIcons.arrowLeft, filled: false, tooltip: 'Back', onTap: () => Navigator.of(context).maybePop()),
          Expanded(
            child: Semantics(
              button: true,
              label: '$title. $subtitle',
              excludeSemantics: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: onRoster,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(width: 38, height: 38, child: DsPhoto(coverUrl, category: category)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.title4.copyWith(fontSize: 16)),
                            const SizedBox(height: 2),
                            Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.micro.c(DsColors.terracotta)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          DsIconButton(LucideIcons.users, filled: false, tooltip: 'Who’s going', onTap: onRoster),
        ],
      ),
    );
  }
}

// ── Pass strip & QR ────────────────────────────────────────────────────────

class _PassStrip extends StatelessWidget {
  const _PassStrip({required this.pass, required this.title, required this.when});
  final EntryPass pass;
  final String title;
  final DateTime when;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(colors: [DsColors.emeraldDeep, Color(0xFF138A64)]),
        ),
        child: Row(
          children: [
            const Icon(LucideIcons.ticket, size: 18, color: Colors.white),
            const SizedBox(width: 10),
            // Label above, code below: the code never gets cut off.
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    [pass.checkedIn ? 'Checked in' : 'Pass code', if (pass.seats > 1) '${pass.seats} spots'].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DsText.micro.c(Colors.white70),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      pass.code,
                      maxLines: 1,
                      style: DsText.labelSm.copyWith(
                        color: Colors.white,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Material(
              color: Colors.white,
              shape: const StadiumBorder(),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () => showPassQr(context, pass: pass, title: title, when: when),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Text(
                    'Show QR',
                    style: DsText.micro.copyWith(color: DsColors.ink, fontWeight: FontWeight.w800),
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

/// Full-brightness QR for the door. Kept here until Passes (step 5) owns it.
Future<void> showPassQr(BuildContext context, {required EntryPass pass, required String title, required DateTime when}) {
  HapticFeedback.selectionClick();
  return showDsSheet<void>(
    context,
    title: 'Your entry pass',
    subtitle: '$title · ${ChatClock.plan(when)}',
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(DsRadius.lg),
            border: Border.all(color: DsColors.border),
          ),
          child: Semantics(
            label: 'Entry QR code ${pass.code}',
            image: true,
            child: QrImageView(
              data: pass.code,
              size: 220,
              padding: EdgeInsets.zero,
              eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: DsColors.ink),
              dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: DsColors.ink),
            ),
          ),
        ),
        const SizedBox(height: 16),
        SelectableText(pass.code, style: DsText.title2.copyWith(letterSpacing: 4, fontFeatures: const [FontFeature.tabularFigures()])),
        const SizedBox(height: 6),
        Text(pass.seats > 1 ? 'Admits ${pass.seats}. Show this at the door.' : 'Show this at the door.', style: DsText.caption),
      ],
    ),
  );
}

// ── Match & icebreaker ─────────────────────────────────────────────────────

class _MatchCard extends StatelessWidget {
  const _MatchCard({required this.detail, required this.onAsk, required this.onRoster});
  final GroupDetail detail;
  final VoidCallback? onAsk;
  final VoidCallback onRoster;

  @override
  Widget build(BuildContext context) {
    final d = detail;
    final others = d.roster.where((m) => !m.isYou).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DsCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(LucideIcons.sparkles, size: 16, color: DsColors.violet),
                const SizedBox(width: 6),
                Text('NYTO MATCH & ICEBREAKER', style: DsText.eyebrow.c(DsColors.violet)),
              ],
            ),
            const SizedBox(height: 10),
            if (d.match != null) ...[
              Text(d.match!.line, style: DsText.bodyStrong),
              if (d.match!.interests.length > 1) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final i in d.match!.interests)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(color: DsColors.violetSoft, borderRadius: BorderRadius.circular(999)),
                        child: Text(i, style: DsText.micro.c(DsColors.violet)),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
            ] else if (others.isNotEmpty) ...[
              Text(
                others.length == 1 ? 'You and ${others.first.firstName} so far.' : 'You and ${others.length} others so far.',
                style: DsText.bodyStrong,
              ),
              const SizedBox(height: 12),
            ],
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: DsColors.canvas, borderRadius: BorderRadius.circular(14)),
              child: Text('“${d.icebreaker}”', style: DsText.quote.copyWith(fontSize: 16)),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (onAsk != null)
                  Expanded(
                    child: DsButton(
                      'Ask the group',
                      icon: LucideIcons.send,
                      style: DsButtonStyle.soft,
                      size: DsButtonSize.sm,
                      onTap: onAsk,
                    ),
                  ),
                if (onAsk != null) const SizedBox(width: 8),
                Expanded(
                  child: DsButton(
                    'Who’s going',
                    icon: LucideIcons.users,
                    style: DsButtonStyle.outline,
                    size: DsButtonSize.sm,
                    onTap: onRoster,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
