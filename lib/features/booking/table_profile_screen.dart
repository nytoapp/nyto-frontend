import 'dart:async';

import 'package:flutter/material.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/domain/table.dart';

/// Table profile — asked once at first booking, then reused for matching.
/// Singles tables also ask who the guest would like to meet.
///
/// Pops with `true` once saved.
class TableProfileScreen extends StatefulWidget {
  const TableProfileScreen({
    super.key,
    required this.table,
  });

  final UpcomingTable table;

  @override
  State<TableProfileScreen> createState() => _TableProfileScreenState();
}

class _Choice {
  const _Choice(this.id, this.title, this.subtitle, this.icon);

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
}

const _styles = [
  _Choice('calm', 'Calm', 'Good listener, slower pace', Icons.hearing_outlined),
  _Choice('mixed', 'A mix', 'Depends on the room', Icons.tune_rounded),
  _Choice(
    'lively',
    'Lively',
    'Here for the stories and the laughs',
    Icons.forum_outlined,
  ),
];

const _intents = [
  _Choice('women', 'Women', '', Icons.person_outline_rounded),
  _Choice('men', 'Men', '', Icons.person_outline_rounded),
  _Choice('open', 'Open to all', '', Icons.diversity_3_outlined),
];

class _TableProfileScreenState extends State<TableProfileScreen> {
  String? _style;
  String? _intent;
  final _line = TextEditingController();
  bool _saving = false;
  String? _error;

  bool get _singles => widget.table.tableType == NytoTableType.singles;

  bool get _canSave {
    if (_style == null) return false;
    if (_singles && _intent == null) return false;
    return true;
  }

  String? get _missing {
    if (_style == null) return 'Pick how you are at the table to continue.';
    if (_singles && _intent == null) {
      return 'Pick who you’d like to meet to continue.';
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _prefill();
  }

  /// Pre-select anything the guest already told us.
  Future<void> _prefill() async {
    try {
      final me = await authApi.me().timeout(const Duration(seconds: 6));
      final raw = me['user'];
      if (raw is! Map || !mounted) return;
      final style = raw['conversationStyle'] as String?;
      final intent = raw['datingIntent'] as String?;
      final line = raw['tableOneLiner'] as String?;
      setState(() {
        if (_style == null && _styles.any((c) => c.id == style)) {
          _style = style;
        }
        if (_intent == null && _intents.any((c) => c.id == intent)) {
          _intent = intent;
        }
        if (_line.text.isEmpty && line != null) _line.text = line;
      });
    } catch (_) {
      // Prefill is a nicety; the form works without it.
    }
  }

  @override
  void dispose() {
    _line.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_canSave || _saving) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await authApi.updateMe({
        'conversationStyle': _style,
        if (_line.text.trim().isNotEmpty) 'tableOneLiner': _line.text.trim(),
        if (_singles) 'datingIntent': _intent,
      }).timeout(const Duration(seconds: 10));
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on TimeoutException {
      _fail('The request timed out. Check your connection and try again.');
    } catch (err) {
      _fail(
        err
            .toString()
            .replaceFirst(RegExp(r'^(Exception|Bad state):\s*'), '')
            .trim(),
      );
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = message.isEmpty ? 'Something went wrong.' : message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    Widget reveal(int i, Widget child) =>
        reduceMotion ? child : NytoReveal(index: i, child: child);

    return Scaffold(
      backgroundColor: NytoColors.ground,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(
                NytoSpace.gutter - 2,
                NytoSpace.xxs,
                NytoSpace.gutter,
                0,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: NytoBackButton(),
              ),
            ),
            Expanded(
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(
                  NytoSpace.gutter,
                  NytoSpace.md,
                  NytoSpace.gutter,
                  NytoSpace.xl,
                ),
                children: [
                  reveal(
                    0,
                    const NytoScreenTitle(
                      eyebrow: 'Table profile',
                      title: 'How should we seat you?',
                      subtitle: 'We use this to balance the table. It’s never '
                          'shown on your profile.',
                    ),
                  ),
                  const SizedBox(height: NytoSpace.section),
                  reveal(
                    1,
                    _Group(
                      title: 'At the table, you’re…',
                      choices: _styles,
                      selected: _style,
                      onSelect: (id) => setState(() => _style = id),
                    ),
                  ),
                  if (_singles) ...[
                    const SizedBox(height: NytoSpace.section),
                    reveal(
                      2,
                      _Group(
                        title: 'Who would you like to meet?',
                        subtitle: 'Singles tables welcome all identities and '
                            'orientations.',
                        choices: _intents,
                        selected: _intent,
                        onSelect: (id) => setState(() => _intent = id),
                        compact: true,
                      ),
                    ),
                  ],
                  const SizedBox(height: NytoSpace.section),
                  reveal(
                    3,
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const NytoSectionHeader(
                          title: 'One line about you',
                          subtitle: 'Optional. It helps us seat you well.',
                        ),
                        const SizedBox(height: NytoSpace.sm),
                        TextField(
                          controller: _line,
                          maxLength: 80,
                          textCapitalization: TextCapitalization.sentences,
                          style: NytoText.body,
                          cursorColor: NytoColors.cta,
                          decoration: InputDecoration(
                            hintText: 'New in the city, into long dinners',
                            hintStyle: NytoText.body.copyWith(
                              color: NytoColors.muted,
                            ),
                            counterStyle: NytoText.caption,
                            filled: true,
                            fillColor: NytoColors.surfaceElevated,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: NytoSpace.md,
                              vertical: NytoSpace.md,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius:
                                  BorderRadius.circular(NytoRadius.input),
                              borderSide:
                                  const BorderSide(color: NytoColors.border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius:
                                  BorderRadius.circular(NytoRadius.input),
                              borderSide: const BorderSide(
                                color: NytoColors.cta,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(
                NytoSpace.gutter,
                NytoSpace.sm,
                NytoSpace.gutter,
                NytoSpace.sm +
                    (keyboard ? 0 : (bottom > 0 ? bottom : NytoSpace.xs)),
              ),
              decoration: const BoxDecoration(
                color: NytoColors.surfaceElevated,
                border: Border(top: BorderSide(color: NytoColors.border)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null) ...[
                    NytoErrorBanner(
                      title: 'We couldn’t save that',
                      message: _error!,
                      onDismiss: () => setState(() => _error = null),
                      onRetry: _save,
                    ),
                    const SizedBox(height: NytoSpace.sm),
                  ],
                  NytoButton(
                    label: 'Save and continue',
                    loading: _saving,
                    onPressed: _canSave ? _save : null,
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    child: _missing == null
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                            padding: const EdgeInsets.only(top: NytoSpace.xs),
                            child: Text(
                              _missing!,
                              textAlign: TextAlign.center,
                              style: NytoText.caption,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({
    required this.title,
    required this.choices,
    required this.selected,
    required this.onSelect,
    this.subtitle,
    this.compact = false,
  });

  final String title;
  final String? subtitle;
  final List<_Choice> choices;
  final String? selected;
  final ValueChanged<String> onSelect;

  /// Single-line rows (no description).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NytoSectionHeader(title: title, subtitle: subtitle),
        const SizedBox(height: NytoSpace.sm),
        for (var i = 0; i < choices.length; i++) ...[
          if (i > 0) const SizedBox(height: NytoSpace.xs),
          _ChoiceTile(
            choice: choices[i],
            selected: selected == choices[i].id,
            compact: compact,
            onTap: () => onSelect(choices[i].id),
          ),
        ],
      ],
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.choice,
    required this.selected,
    required this.compact,
    required this.onTap,
  });

  final _Choice choice;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: selected,
      label: compact ? choice.title : '${choice.title}. ${choice.subtitle}',
      excludeSemantics: true,
      child: NytoCard(
        selected: selected,
        flat: true,
        onTap: onTap,
        padding: EdgeInsets.symmetric(
          horizontal: NytoSpace.md,
          vertical: compact ? NytoSpace.sm : NytoSpace.md,
        ),
        child: Row(
          children: [
            Icon(
              choice.icon,
              size: 20,
              color: selected ? NytoColors.cta : NytoColors.subtext,
            ),
            const SizedBox(width: NytoSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    choice.title,
                    style: NytoText.bodyStrong.copyWith(
                      color: selected ? NytoColors.ctaDeep : NytoColors.headline,
                    ),
                  ),
                  if (!compact && choice.subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(choice.subtitle, style: NytoText.footnote),
                  ],
                ],
              ),
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                key: ValueKey(selected),
                size: 22,
                color: selected ? NytoColors.cta : NytoColors.borderStrong,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// True when the guest has answered everything matching needs for [type].
bool tableProfileComplete(Map<String, dynamic>? user, NytoTableType type) {
  if (user == null) return false;
  final style = user['conversationStyle'] as String?;
  if (style == null || style.isEmpty) return false;
  if (type == NytoTableType.singles) {
    final intent = user['datingIntent'] as String?;
    if (intent == null || intent.isEmpty) return false;
  }
  return true;
}
