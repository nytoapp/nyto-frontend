import 'package:flutter/foundation.dart';
import 'package:nyto_app/core/theme/ds_tokens.dart';
import 'package:nyto_app/features/onboarding/interest_catalog.dart';
import 'package:nyto_app/features/onboarding/models/bubble_carousel_item.dart';

/// One bubble on the "What are you into?" step: an Explore category plus the
/// interests shown under it while it's centred.
@immutable
class InterestBubble {
  const InterestBubble({required this.category, required this.title, required this.description, required this.interestIds});

  final DsCategory category;
  final String title;
  final String description;

  /// Ids from [interestCatalog] (stored on the profile, so never renamed).
  final List<String> interestIds;

  String get id => category.name;

  BubbleCarouselItem get item => BubbleCarouselItem.category(category, id: id, title: title, description: description);
}

/// Same six categories as Explore, in the same order, so what someone picks
/// here is exactly what lights up when they land on Explore.
const interestBubbles = <InterestBubble>[
  InterestBubble(
    category: DsCategory.dining,
    title: 'Dining & drinks',
    description: 'Supper clubs, brunches, chai runs and tasting tables.',
    interestIds: ['fine_dining', 'brunch', 'street_food', 'tea_coffee', 'craft_beer', 'cocktails'],
  ),
  InterestBubble(
    category: DsCategory.sports,
    title: 'Sports & fitness',
    description: 'Watch parties, weekend runs and a game on the court.',
    interestIds: ['cricket', 'football', 'badminton', 'pickleball', 'running', 'yoga'],
  ),
  InterestBubble(
    category: DsCategory.movies,
    title: 'Movies & arts',
    description: 'Premieres, indie screenings, comedy and gallery walks.',
    interestIds: ['film', 'telugu_cinema', 'standup', 'theatre', 'art', 'photography'],
  ),
  InterestBubble(
    category: DsCategory.games,
    title: 'Games & puzzles',
    description: 'Board-game tables, quiz nights and escape rooms.',
    interestIds: ['board_games', 'quizzes', 'escape_rooms', 'chess', 'cards', 'gaming'],
  ),
  InterestBubble(
    category: DsCategory.music,
    title: 'Music & live',
    description: 'Gigs, vinyl sessions, jazz and a good karaoke.',
    interestIds: ['music', 'concerts', 'indie', 'jazz', 'karaoke', 'vinyl'],
  ),
  InterestBubble(
    category: DsCategory.work,
    title: 'Ideas & work',
    description: 'Founders, builders, readers and curious minds.',
    interestIds: ['startups', 'tech', 'design', 'ai', 'investing', 'books'],
  ),
];

/// Display label + emoji for a catalog id.
({String label, String emoji})? interestById(String id) {
  for (final group in interestCatalog) {
    for (final item in group.items) {
      if (item.id == id) return (label: item.label, emoji: item.emoji);
    }
  }
  return null;
}
