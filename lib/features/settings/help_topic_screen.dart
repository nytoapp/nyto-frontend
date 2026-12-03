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
        gettingStarted => 'How a NYTO table comes together.',
        reservations => 'Seats, holds, cancelling and refunds.',
        account => 'Signing in, your profile and your data.',
        safety => 'Who you sit with and what to do if something’s off.',
        partnerships => 'For restaurants and hosts.',
        _ => 'Answers from the NYTO team.',
      };

  static List<HelpArticle> articlesFor(String title) {
    switch (title) {
      case gettingStarted:
        return const [
          (
            heading: 'How NYTO works',
            body:
                'Book a seat at a shared table in a good Hyderabad restaurant. '
                'Up to six guests, matched to get along. About 24 hours before '
                'the night your table is revealed and a group chat opens.',
          ),
          (
            heading: 'Your first booking',
            body:
                'Pick a table from Home, choose your seats and pay to confirm. '
                'Your booking and entry code live in My bookings.',
          ),
          (
            heading: 'On the night',
            body:
                'Show your entry code at the door and the venue team will '
                'check you in. Each night you attend adds to your streak.',
          ),
        ];
      case reservations:
      // Previous topic names, kept for older call sites.
      case 'Events & reservations':
        return const [
          (
            heading: 'When booking opens',
            body:
                'Weekend nights open on Thursday at 9 AM. Weekday nights open '
                'three days before, also at 9 AM. Until then a table shows a '
                'countdown.',
          ),
          (
            heading: 'Your seat is held while you pay',
            body:
                'Starting checkout holds your seat for 20 minutes. If payment '
                'doesn’t finish in that time, the seat goes back on the table.',
          ),
          (
            heading: 'Cancelling and refunds',
            body:
                'Cancel from the booking in My bookings. Paid seats are '
                'refunded to your original payment method through Razorpay.',
          ),
          (
            heading: 'Prices and GST',
            body:
                'The seat price is shown up front. GST at 5% is added at '
                'checkout, and you see the full total before you pay.',
          ),
        ];
      case account:
      case 'Your account & app':
        return const [
          (
            heading: 'Signing in',
            body:
                'NYTO has no password. You sign in with Google, Apple, '
                'Facebook, or a one-time code sent to your phone or email.',
          ),
          (
            heading: 'Your profile',
            body:
                'Your first name and table one-liner can be edited from '
                'Profile. Your one-liner is shown to tablemates after the night.',
          ),
          (
            heading: 'Deleting your account',
            body:
                'Go to Profile, then Login & security, then Delete account. '
                'This removes your account for good.',
          ),
        ];
      case safety:
      case 'Safety & security':
        return const [
          (
            heading: 'Verified guests',
            body:
                'Every guest verifies their identity before booking, and every '
                'night is hosted at a real venue.',
          ),
          (
            heading: 'At the table',
            body:
                'Be kind, listen as much as you talk, and leave if you ever '
                'feel uncomfortable. The venue team is there to help.',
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
            heading: 'Host with NYTO',
            body:
                'Restaurants can host NYTO tables. Message the NYTO team from '
                'Help Center with your venue name and area, and we’ll get in '
                'touch.',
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
