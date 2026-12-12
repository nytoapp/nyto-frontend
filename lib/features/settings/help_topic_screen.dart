import 'package:flutter/material.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/settings/open_ticket_sheet.dart';
import 'package:nyto_app/features/settings/settings_chrome.dart';

typedef HelpArticle = ({String heading, String body});

/// One help topic: serif title, readable answer cards, and a way out to a
/// real person at the bottom.
class HelpTopicScreen extends StatelessWidget {
  const HelpTopicScreen({
    super.key,
    required this.title,
    required this.articles,
    this.highlight,
  });

  final String title;
  final List<HelpArticle> articles;

  /// Heading to show first (from a Help Center search hit).
  final String? highlight;

  @override
  Widget build(BuildContext context) {
    final ordered = [...articles];
    if (highlight != null) {
      final i = ordered.indexWhere((a) => a.heading == highlight);
      if (i > 0) ordered.insert(0, ordered.removeAt(i));
    }
    final reduce = MediaQuery.disableAnimationsOf(context);

    return SettingsPageScaffold(
      title: 'Help',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          NytoSpace.gutter,
          NytoSpace.xs,
          NytoSpace.gutter,
          NytoSpace.xxl,
        ),
        children: [
          SettingsIntro(
            eyebrow: 'Help Center',
            title: title,
            body: HelpTopics.summaryFor(title),
          ),
          for (var i = 0; i < ordered.length; i++) ...[
            if (reduce)
              _ArticleCard(article: ordered[i])
            else
              NytoReveal(index: i, child: _ArticleCard(article: ordered[i])),
            const SizedBox(height: NytoSpace.sm),
          ],
          const SizedBox(height: NytoSpace.lg),
          Center(
            child: Text(
              'Still stuck?',
              style: NytoText.footnote,
            ),
          ),
          const SizedBox(height: NytoSpace.xxs),
          Center(
            child: NytoButton.text(
              label: 'Message the NYTO team',
              trailingIcon: Icons.arrow_forward_rounded,
              onPressed: () => showOpenTicketSheet(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _ArticleCard extends StatelessWidget {
  const _ArticleCard({required this.article});

  final HelpArticle article;

  @override
  Widget build(BuildContext context) {
    return NytoCard(
      flat: true,
      padding: const EdgeInsets.fromLTRB(
        NytoSpace.lg,
        NytoSpace.md,
        NytoSpace.lg,
        NytoSpace.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(article.heading, style: NytoText.headline),
          ),
          const SizedBox(height: NytoSpace.xs),
          Text(article.body, style: NytoText.body.on(NytoColors.subtext)),
        ],
      ),
    );
  }
}

/// Help copy shown in the app. Keep it true to what the product does today.
class HelpTopics {
  HelpTopics._();

  static const gettingStarted = 'Getting started';
  static const reservations = 'Bookings & payments';
  static const account = 'Your account';
  static const safety = 'Safety & trust';
  static const partnerships = 'Hosting & partnerships';

  /// Topics in display order, with their row icon.
  static const all = <({String title, IconData icon})>[
    (title: gettingStarted, icon: Icons.door_front_door_outlined),
    (title: reservations, icon: Icons.event_available_outlined),
    (title: account, icon: Icons.person_outline_rounded),
    (title: safety, icon: Icons.shield_outlined),
    (title: partnerships, icon: Icons.storefront_outlined),
  ];

  static String summaryFor(String title) => switch (title) {
        gettingStarted => 'How NYTO plans work, from booking to the door.',
        reservations => 'Spots, holds, cancelling and refunds.',
        account => 'Signing in, your profile and your data.',
        safety => 'Who you meet and what to do if something’s off.',
        partnerships => 'Hosting your own plan, or partnering as a venue.',
        _ => 'Answers from the NYTO team.',
      };

  static List<HelpArticle> articlesFor(String title) {
    switch (title) {
      case gettingStarted:
        return const [
          (
            heading: 'How NYTO works',
            body:
                'Explore shows plans across Hyderabad: dinners, sports, films, '
                'games and more, run by venues, clubs and verified members. '
                'Book a spot for yourself or your crew, meet the group in chat, '
                'and show your pass at the door.',
          ),
          (
            heading: 'Your first booking',
            body:
                'Pick a plan on Explore, choose your spots and pay to confirm. '
                'Your booking and entry code live in Passes.',
          ),
          (
            heading: 'On the day',
            body:
                'Show your entry code at the door and the venue team will '
                'check you in. Each plan you attend adds to your streak.',
          ),
        ];
      case reservations:
      // Previous topic names, kept for older call sites.
      case 'Events & reservations':
        return const [
          (
            heading: 'When booking opens',
            body:
                'Most plans take bookings straight away. Some open at a set '
                'time, and show a countdown on Explore until they do.',
          ),
          (
            heading: 'Your spots are held while you pay',
            body:
                'Starting checkout holds your spots for 20 minutes. If payment '
                'doesn’t finish in that time, the spots are released. If a '
                'payment ever arrives after that, it’s refunded in full.',
          ),
          (
            heading: 'Cancelling and refunds',
            body:
                'Cancel from Passes › Manage. More than 24 hours before: full refund. '
                '3–24 hours before: 50% refund. In the last 3 hours a pass can’t be '
                'cancelled. Refunds go back to your original payment method.',
          ),
          (
            heading: 'Prices and GST',
            body:
                'The price per spot is shown up front. GST at 5% is added at '
                'checkout, and you see the full total before you pay.',
          ),
        ];
      case account:
      case 'Your account & app':
        return const [
          (
            heading: 'Signing in',
            body:
                'NYTO has no password. You join with a one-time code sent to '
                'your phone. If you already have an account you can also sign '
                'in with email, Google or Facebook.',
          ),
          (
            heading: 'Your profile',
            body:
                'Your first name and one-liner can be edited from Profile. '
                'People on your plans see your first name, a verified tick, '
                'your social energy and your one-liner, never your surname.',
          ),
          (
            heading: 'Deleting your account',
            body:
                'Go to Profile, then Login & security, then Delete account. '
                'Cancel any upcoming passes first. Your personal details and '
                'private chats are deleted; past bookings are kept without '
                'your name for our payment records.',
          ),
        ];
      case safety:
      case 'Safety & security':
        return const [
          (
            heading: 'Verified guests',
            body:
                'Every member verifies their identity before booking, and '
                'every host is a verified member, club or venue.',
          ),
          (
            heading: 'On the day',
            body:
                'Be kind, listen as much as you talk, and leave if you ever '
                'feel uncomfortable. The host and venue team are there to help.',
          ),
          (
            heading: 'Blocking and reporting',
            body:
                'You can block anyone from a chat. To report something, '
                'message the NYTO team from Help Center and we’ll follow up.',
          ),
        ];
      case partnerships:
      case 'Partnerships':
        return const [
          (
            heading: 'Host your own plan',
            body:
                'Tap Host a plan on Explore. Members can host up to 8 people; '
                'approved organizers and clubs can host larger events.',
          ),
          (
            heading: 'Partner with NYTO',
            body:
                'Venues, clubs and creators can partner with NYTO. Message the '
                'team from Help Center with your name and area, and we’ll get '
                'in touch.',
          ),
        ];
      default:
        return const [
          (
            heading: 'Need a hand?',
            body:
                'Message the NYTO team from Help Center and a person will get '
                'back to you.',
          ),
        ];
    }
  }
}
