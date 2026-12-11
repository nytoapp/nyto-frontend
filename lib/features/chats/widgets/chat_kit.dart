import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/features/chats/data/chats_models.dart';

/// Building blocks shared by group and private chats.

// ── Time ───────────────────────────────────────────────────────────────────

abstract final class ChatClock {
  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  static DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

  /// "9:41 PM"
  static String time(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
  }

  /// List stamp: "9:41 PM" today, "Yesterday", "Tue" this week, "12 Dec".
  static String stamp(DateTime t, {DateTime? now}) {
    final today = _day(now ?? DateTime.now());
    final diff = today.difference(_day(t)).inDays;
    if (diff <= 0) return time(t);
    if (diff == 1) return 'Yesterday';
    if (diff < 7) return _days[t.weekday - 1];
    return '${t.day} ${_months[t.month - 1]}';
  }

  /// Separator between days: "Today", "Yesterday", "Friday, 12 Dec".
  static String dayLabel(DateTime t, {DateTime? now}) {
    final today = _day(now ?? DateTime.now());
    final diff = today.difference(_day(t)).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    const long = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    return '${long[t.weekday - 1]}, ${t.day} ${_months[t.month - 1]}';
  }

  /// Plan line for a chat row: "Fri 12 Dec · 8:00 PM".
  static String plan(DateTime t) => '${_days[t.weekday - 1]} ${t.day} ${_months[t.month - 1]} · ${time(t)}';

  static bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
}

// ── Avatars ────────────────────────────────────────────────────────────────

/// Initial on a soft colour, stable per person. [you] is solid terracotta,
/// [vivid] is the violet → magenta gradient used for private chats.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    super.key,
    required this.initial,
    required this.seed,
    this.size = 40,
    this.you = false,
    this.vivid = false,
  });

  final String initial;
  final String seed;
  final double size;
  final bool you;
  final bool vivid;

  static const _tones = <(Color, Color)>[
    (DsColors.terracottaSoft, DsColors.terracotta),
    (DsColors.violetSoft, DsColors.violet),
    (DsColors.emeraldSoft, DsColors.emeraldDeep),
    (DsColors.amberSoft, DsColors.amberDeep),
    (DsColors.cobaltSoft, Color(0xFF0369A1)),
    (DsColors.magentaSoft, Color(0xFFBE185D)),
  ];

  @override
  Widget build(BuildContext context) {
    var h = 0;
    for (final c in seed.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    final (bg, fg) = _tones[h % _tones.length];
    final text = Text(
      initial.isEmpty ? '?' : initial.characters.first.toUpperCase(),
      style: DsText.title4.copyWith(fontSize: size * 0.42, color: you || vivid ? Colors.white : fg, height: 1),
    );
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: you ? DsColors.terracotta : (vivid ? null : bg),
          gradient: vivid && !you
              ? const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [DsColors.violet, DsColors.magenta],
                )
              : null,
        ),
        child: text,
      ),
    );
  }
}

class VerifiedTick extends StatelessWidget {
  const VerifiedTick({super.key, this.size = 15});
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Verified',
        child: Icon(LucideIcons.badgeCheck, size: size, color: DsColors.emerald),
      );
}

/// Terracotta count bubble; "99+" past 99.
class UnreadBadge extends StatelessWidget {
  const UnreadBadge(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    return Semantics(
      label: '$count unread',
      child: Container(
        constraints: const BoxConstraints(minWidth: 22),
        height: 22,
        padding: const EdgeInsets.symmetric(horizontal: 7),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: DsColors.terracotta, borderRadius: BorderRadius.circular(11)),
        child: Text(count > 99 ? '99+' : '$count', style: DsText.micro.c(Colors.white)),
      ),
    );
  }
}

// ── Message list ───────────────────────────────────────────────────────────

sealed class _Row {}

class _DayRow extends _Row {
  _DayRow(this.label);
  final String label;
}

class _MsgRow extends _Row {
  _MsgRow(this.message, {required this.mine, required this.firstOfRun, required this.lastOfRun});
  final ChatMessage message;
  final bool mine;
  final bool firstOfRun;
  final bool lastOfRun;
}

/// Bubbles newest at the bottom, with day separators, sender names only at
/// the start of a run, and tap-to-retry on failed sends. Scrolling near the
/// top asks for older messages.
class ChatMessageView extends StatefulWidget {
  const ChatMessageView({
    super.key,
    required this.messages,
    required this.isMine,
    required this.onRetry,
    required this.onDiscard,
    this.onLoadOlder,
    this.loadingOlder = false,
    this.showSenders = true,
    this.header,
    this.empty,
  });

  final List<ChatMessage> messages;
  final bool Function(ChatMessage) isMine;
  final ValueChanged<ChatMessage> onRetry;
  final ValueChanged<ChatMessage> onDiscard;
  final VoidCallback? onLoadOlder;
  final bool loadingOlder;

  /// Group chats name the sender; one-to-one chats do not need to.
  final bool showSenders;

  /// Scrolls with the messages, above the oldest one (icebreaker card).
  final Widget? header;

  /// Shown under [header] when there are no messages yet.
  final Widget? empty;

  @override
  State<ChatMessageView> createState() => _ChatMessageViewState();
}

class _ChatMessageViewState extends State<ChatMessageView> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadOlder);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _maybeLoadOlder() {
    // The list is reversed: the oldest messages are at maxScrollExtent.
    if (widget.onLoadOlder == null || widget.loadingOlder) return;
    if (_scroll.position.extentAfter < 400) widget.onLoadOlder!();
  }

  List<_Row> _rows() {
    final msgs = widget.messages;
    final rows = <_Row>[];
    for (var i = 0; i < msgs.length; i++) {
      final m = msgs[i];
      final prev = i > 0 ? msgs[i - 1] : null;
      final next = i + 1 < msgs.length ? msgs[i + 1] : null;
      if (prev == null || !ChatClock.sameDay(prev.at, m.at)) rows.add(_DayRow(ChatClock.dayLabel(m.at)));
      bool joins(ChatMessage? o) =>
          o != null &&
          o.senderId == m.senderId &&
          ChatClock.sameDay(o.at, m.at) &&
          o.at.difference(m.at).inMinutes.abs() < 5;
      rows.add(_MsgRow(m, mine: widget.isMine(m), firstOfRun: !joins(prev), lastOfRun: !joins(next)));
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows().reversed.toList();
    final tail = <Widget>[
      if (widget.loadingOlder)
        const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
        ),
      if (widget.onLoadOlder == null && widget.header != null) widget.header!,
      if (widget.messages.isEmpty && widget.empty != null) widget.empty!,
    ];
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      itemCount: rows.length + tail.length,
      itemBuilder: (context, i) {
        if (i >= rows.length) return tail[tail.length - 1 - (i - rows.length)];
        return switch (rows[i]) {
          _DayRow(:final label) => _DaySeparator(label),
          final _MsgRow r => _Bubble(
              key: ValueKey(r.message.clientId ?? r.message.id),
              row: r,
              showSender: widget.showSenders,
              onRetry: widget.onRetry,
              onDiscard: widget.onDiscard,
            ),
        };
      },
    );
  }
}

class _DaySeparator extends StatelessWidget {
  const _DaySeparator(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(color: DsColors.cream, borderRadius: BorderRadius.circular(999)),
            child: Text(label, style: DsText.micro.c(DsColors.muted)),
          ),
        ),
      );
}

class _Bubble extends StatelessWidget {
  const _Bubble({super.key, required this.row, required this.showSender, required this.onRetry, required this.onDiscard});

  final _MsgRow row;
  final bool showSender;
  final ValueChanged<ChatMessage> onRetry;
  final ValueChanged<ChatMessage> onDiscard;

  @override
  Widget build(BuildContext context) {
    final m = row.message;
    final mine = row.mine;
    final failed = m.state == SendState.failed;
    const r = Radius.circular(18);
    const tight = Radius.circular(5);

    final bubble = Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.74),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: mine ? DsColors.ink : DsColors.card,
        border: mine ? null : Border.all(color: DsColors.border),
        // The tight corner points at the sender, as in the design: top-left
        // for others (beside their name), bottom-right for mine.
        borderRadius: mine
            ? BorderRadius.only(topLeft: r, topRight: row.firstOfRun ? r : tight, bottomLeft: r, bottomRight: tight)
            : BorderRadius.only(topLeft: tight, topRight: r, bottomLeft: row.lastOfRun ? r : tight, bottomRight: r),
      ),
      child: Text(
        m.body,
        style: DsText.body.copyWith(fontSize: 15, height: 1.4, color: mine ? Colors.white : DsColors.ink),
      ),
    );

    final meta = row.lastOfRun || failed
        ? Padding(
            padding: const EdgeInsets.only(top: 4, left: 4, right: 4),
            child: failed
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.circleAlert, size: 13, color: DsColors.danger),
                      const SizedBox(width: 4),
                      Text('Not sent · Tap to retry', style: DsText.micro.c(DsColors.danger)),
                    ],
                  )
                : Text(
                    m.state == SendState.sending ? 'Sending…' : ChatClock.time(m.at),
                    style: DsText.micro.copyWith(fontWeight: FontWeight.w600, color: DsColors.faint),
                  ),
          )
        : const SizedBox.shrink();

    Widget content = Column(
      crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        if (!mine && showSender && row.firstOfRun)
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 3),
            child: Text(m.senderName, style: DsText.micro.c(DsColors.ink2)),
          ),
        AnimatedOpacity(
          duration: const Duration(milliseconds: 180),
          opacity: m.state == SendState.sending ? 0.6 : 1,
          child: bubble,
        ),
        meta,
      ],
    );

    if (failed) {
      content = GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onRetry(m);
        },
        onLongPress: () => onDiscard(m),
        child: content,
      );
    } else {
      content = GestureDetector(
        onLongPress: () {
          HapticFeedback.mediumImpact();
          Clipboard.setData(ClipboardData(text: m.body));
          showDsToast(context, 'Message copied', icon: LucideIcons.copy);
        },
        child: content,
      );
    }

    return Padding(
      padding: EdgeInsets.only(top: row.firstOfRun ? 10 : 2),
      child: Row(
        mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!mine && showSender) ...[
            SizedBox(
              width: 32,
              child: row.lastOfRun ? PersonAvatar(initial: m.senderInitial, seed: m.senderId, size: 32) : null,
            ),
            const SizedBox(width: 8),
          ],
          Flexible(child: content),
        ],
      ),
    );
  }
}

// ── Composer ───────────────────────────────────────────────────────────────

class ChatComposer extends StatefulWidget {
  const ChatComposer({
    super.key,
    required this.onSend,
    this.hint = 'Message…',
    this.closedNotice,
  });

  final ValueChanged<String> onSend;
  final String hint;

  /// When set, the composer is replaced by this note (chat closed, waiting
  /// for acceptance…).
  final String? closedNotice;

  @override
  State<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends State<ChatComposer> {
  final _text = TextEditingController();
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(() {
      final has = _text.text.trim().isNotEmpty;
      if (has != _hasText) setState(() => _hasText = has);
    });
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _send() {
    final body = _text.text.trim();
    if (body.isEmpty) return;
    HapticFeedback.lightImpact();
    widget.onSend(body);
    _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final notice = widget.closedNotice;
    return Container(
      padding: EdgeInsets.fromLTRB(12, 10, 12, 10 + bottom),
      decoration: const BoxDecoration(
        color: DsColors.card,
        border: Border(top: BorderSide(color: DsColors.border)),
      ),
      child: notice != null
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
              child: Row(
                children: [
                  const Icon(LucideIcons.lock, size: 16, color: DsColors.muted),
                  const SizedBox(width: 10),
                  Expanded(child: Text(notice, style: DsText.caption)),
                ],
              ),
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 46),
                    decoration: BoxDecoration(
                      color: DsColors.canvas,
                      borderRadius: BorderRadius.circular(23),
                      border: Border.all(color: DsColors.border),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    alignment: Alignment.centerLeft,
                    child: TextField(
                      controller: _text,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: 4000,
                      textCapitalization: TextCapitalization.sentences,
                      style: DsText.body.copyWith(color: DsColors.ink, fontSize: 15),
                      decoration: InputDecoration(
                        isCollapsed: true,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        counterText: '',
                        hintText: widget.hint,
                        hintStyle: DsText.body.copyWith(color: DsColors.faint, fontSize: 15),
                        contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Semantics(
                  button: true,
                  label: 'Send',
                  child: GestureDetector(
                    onTap: _hasText ? _send : null,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: _hasText ? DsGradients.brand : null,
                        color: _hasText ? null : DsColors.cream,
                      ),
                      child: Icon(LucideIcons.sendHorizontal, size: 20, color: _hasText ? Colors.white : DsColors.faint),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

/// Centered message for an empty, failed or loading state.
class ChatsEmpty extends StatelessWidget {
  const ChatsEmpty({super.key, required this.icon, required this.title, required this.body, this.action});
  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(32, 48, 32, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(color: DsColors.cream, shape: BoxShape.circle),
              child: Icon(icon, size: 28, color: DsColors.muted),
            ),
            const SizedBox(height: 16),
            Text(title, textAlign: TextAlign.center, style: DsText.title4),
            const SizedBox(height: 6),
            Text(body, textAlign: TextAlign.center, style: DsText.callout),
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      );
}
