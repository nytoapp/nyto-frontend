import 'package:flutter/material.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/settings/help_topic_screen.dart';
import 'package:nyto_app/features/settings/open_ticket_sheet.dart';
import 'package:nyto_app/features/settings/settings_chrome.dart';

/// Help Center: search across every answer, browse topics, or message the
/// team (creates a real support ticket).
class HelpCenterScreen extends StatefulWidget {
  const HelpCenterScreen({super.key});

  @override
  State<HelpCenterScreen> createState() => _HelpCenterScreenState();
}

class _HelpCenterScreenState extends State<HelpCenterScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String get _query => _search.text.trim().toLowerCase();

  List<({String topic, HelpArticle article})> get _hits {
    final q = _query;
    if (q.isEmpty) return const [];
    return [
      for (final t in HelpTopics.all)
        for (final a in HelpTopics.articlesFor(t.title))
          if (a.heading.toLowerCase().contains(q) ||
              a.body.toLowerCase().contains(q) ||
              t.title.toLowerCase().contains(q))
            (topic: t.title, article: a),
    ];
  }

  void _openTopic(String title, {String? highlight}) {
    FocusScope.of(context).unfocus();
    openSettingsPage<void>(
      context,
      HelpTopicScreen(
        title: title,
        articles: HelpTopics.articlesFor(title),
        highlight: highlight,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final searching = _query.isNotEmpty;
    final hits = _hits;

    return SettingsPageScaffold(
      title: 'Help Center',
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusScope.of(context).unfocus(),
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(
            NytoSpace.gutter,
            NytoSpace.xs,
            NytoSpace.gutter,
            NytoSpace.xxl,
          ),
          children: [
            const SettingsIntro(
              title: 'How can we help?',
              body: 'Search the answers, or pick a topic.',
            ),
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              style: NytoText.body,
              decoration: InputDecoration(
                hintText: 'Search help',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: searching
                    ? IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: () => setState(_search.clear),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: NytoSpace.xl),
            AnimatedSwitcher(
              duration: settingsMotion(
                context,
                const Duration(milliseconds: 180),
              ),
              switchInCurve: Curves.easeOutCubic,
              child: searching
                  ? _buildResults(hits)
                  : _buildTopics(),
            ),
            const SizedBox(height: NytoSpace.section),
            _ContactCard(onTap: () => showOpenTicketSheet(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildTopics() {
    return Column(
      key: const ValueKey('topics'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SettingsSectionLabel('Topics'),
        SettingsGlassGroup(
          children: [
            for (final t in HelpTopics.all)
              SettingsNavRow(
                icon: t.icon,
                label: t.title,
                subtitle: HelpTopics.summaryFor(t.title),
                onTap: () => _openTopic(t.title),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildResults(List<({String topic, HelpArticle article})> hits) {
    if (hits.isEmpty) {
      return Padding(
        key: const ValueKey('empty'),
        padding: const EdgeInsets.symmetric(vertical: NytoSpace.lg),
        child: NytoEmptyState(
          icon: Icons.search_off_rounded,
          title: 'No answers for “${_search.text.trim()}”',
          message: 'Try a shorter word, or message the team below.',
          secondaryLabel: 'Clear search',
          onSecondary: () => setState(_search.clear),
        ),
      );
    }
    return Column(
      key: const ValueKey('results'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSectionLabel(
          hits.length == 1 ? '1 answer' : '${hits.length} answers',
        ),
        SettingsGlassGroup(
          children: [
            for (final h in hits)
              SettingsNavRow(
                icon: Icons.article_outlined,
                label: h.article.heading,
                subtitle: h.topic,
                onTap: () => _openTopic(h.topic, highlight: h.article.heading),
              ),
          ],
        ),
      ],
    );
  }
}

class _ContactCard extends StatelessWidget {
  const _ContactCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return NytoCard(
      padding: const EdgeInsets.fromLTRB(
        NytoSpace.xl,
        NytoSpace.xl,
        NytoSpace.xl,
        NytoSpace.xl,
      ),
      child: Column(
        children: [
          const NytoIconTile(
            icon: Icons.chat_bubble_outline_rounded,
            size: 48,
            accent: true,
          ),
          const SizedBox(height: NytoSpace.md),
          Text(
            'Still need a hand?',
            textAlign: TextAlign.center,
            style: NytoText.title3,
          ),
          const SizedBox(height: NytoSpace.xs),
          Text(
            'Message the NYTO team. A person reads every note and will get '
            'back to you.',
            textAlign: TextAlign.center,
            style: NytoText.callout,
          ),
          const SizedBox(height: NytoSpace.lg),
          NytoButton(
            label: 'Contact NYTO',
            icon: Icons.edit_outlined,
            onPressed: onTap,
          ),
        ],
      ),
    );
  }
}
