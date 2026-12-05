import 'package:flutter/material.dart';

import 'package:nyto_app/features/onboarding/models/bubble_carousel_item.dart';

/// Shared onboarding state for the short Get started → home path.
class OnboardingData {
  /// Goals → … → notifications (verification is at booking / Profile).
  static const totalSteps = 10;

  /// Max interests at signup; deeper topics come at booking.
  static const maxInterests = 5;

  final Set<String> goals = {};
  final Set<String> nightPreferences = {};
  String? gender;
  String authMethod = 'phone'; // phone | email | google | apple | facebook
  String? googleAccount;
  String? appleAccount;
  String? facebookAccount;
  String email = '';
  String firstName = '';
  String phone = '';
  String countryDial = '+91';
  String countryCode = 'IN';
  /// ISO yyyy-MM-dd when set.
  String? dateOfBirth;
  /// introverted | ambiverted | extroverted
  String? socialEnergy;
  final Set<String> interests = {};
  /// Custom interests added via search (id → display label). AI later.
  final Map<String, String> customInterestLabels = {};
  bool notificationsEnabled = false;
  bool digilockerLinked = false;
  bool selfieCaptured = false;

  String get interestLabelHint {
    if (interests.isEmpty) return 'what you love';
    final id = interests.first;
    for (final group in OnboardingOptions.interestGroups) {
      for (final item in group.items) {
        if (item.id == id) return item.label.toLowerCase();
      }
    }
    return customInterestLabels[id]?.toLowerCase() ?? 'what you love';
  }

  /// Display labels of the chosen evening types, in carousel order.
  List<String> get nightPreferenceLabels => [
        for (final item in OnboardingOptions.nightPreferences)
          if (nightPreferences.contains(item.id)) item.title,
      ];

  /// Display labels of the chosen interests, in picking order.
  List<String> get interestLabels {
    final labels = <String>[];
    for (final id in interests) {
      String? label = customInterestLabels[id];
      for (final item in OnboardingOptions.interests) {
        if (item.id == id) label = item.label;
      }
      if (label != null) labels.add(label);
    }
    return labels;
  }

  /// "Introverted" / "Ambiverted" / "Extroverted", or null if not chosen.
  String? get socialEnergyLabel {
    for (final e in OnboardingOptions.socialEnergies) {
      if (e.id == socialEnergy) return e.label;
    }
    return null;
  }

  Map<String, dynamic> toProfilePatch() {
    final body = <String, dynamic>{};
    final name = firstName.trim();
    if (name.isNotEmpty) body['firstName'] = name;
    if (gender != null && gender!.isNotEmpty) body['gender'] = gender;
    if (interests.isNotEmpty) body['interests'] = interests.toList();
    if (nightPreferences.isNotEmpty) {
      body['nightPreferences'] = nightPreferences.toList();
    }
    if (dateOfBirth != null && dateOfBirth!.isNotEmpty) {
      body['dateOfBirth'] = dateOfBirth;
    }
    if (socialEnergy != null && socialEnergy!.isNotEmpty) {
      body['socialEnergy'] = socialEnergy;
    }
    // Phone is already the verified identity from OTP. Sending it again
    // rewrites the country code and the server rejects the whole profile,
    // which is why firstName stayed "Guest".
    return body;
  }
}

class CountryDial {
  const CountryDial({
    required this.code,
    required this.name,
    required this.dial,
    required this.flag,
    this.minLen = 8,
    this.maxLen = 12,
  });

  final String code;
  final String name;
  final String dial;
  final String flag;
  final int minLen;
  final int maxLen;
}

class InterestGroup {
  const InterestGroup({
    required this.id,
    required this.label,
    required this.items,
  });

  final String id;
  final String label;
  final List<({String id, String label})> items;
}

class OnboardingOptions {
  static const goals = <({String id, String label, String hint})>[
    (
      id: 'discover',
      label: 'Discover',
      hint: 'Show me evenings worth going out for.',
    ),
    (
      id: 'meet',
      label: 'Meet',
      hint: 'I want to meet interesting new people.',
    ),
    (
      id: 'join',
      label: 'Join',
      hint: 'I want to find my regular crowd.',
    ),
    (
      id: 'build',
      label: 'Build',
      hint: 'I want to host and grow my own community.',
    ),
    (
      id: 'surprise_me',
      label: 'Surprise me',
      hint: 'Take me somewhere I wouldn’t go on my own.',
    ),
  ];

  static final nightPreferences = <BubbleCarouselItem>[
    const BubbleCarouselItem(
      id: 'dinner_supper',
      title: 'Dinner & supper clubs',
      description: 'Good food. New people. Great conversations.',
      icon: Icons.restaurant_rounded,
    ),
    const BubbleCarouselItem(
      id: 'drinks_nightlife',
      title: 'Drinks & nightlife',
      description: 'Bars, lounges, parties and late nights.',
      icon: Icons.local_bar_rounded,
    ),
    const BubbleCarouselItem(
      id: 'fitness_wellness',
      title: 'Fitness & wellness',
      description: 'Workouts, runs, sports and active experiences.',
      icon: Icons.fitness_center_rounded,
    ),
    const BubbleCarouselItem(
      id: 'lunch_day',
      title: 'Lunch & day plans',
      description: 'Brunches, lunches and daytime experiences.',
      icon: Icons.wb_sunny_rounded,
    ),
    const BubbleCarouselItem(
      id: 'parties_celebrations',
      title: 'Parties & celebrations',
      description: 'Something social, energetic and fun.',
      icon: Icons.celebration_rounded,
    ),
    const BubbleCarouselItem(
      id: 'interesting_people',
      title: 'Interesting people',
      description: 'Founders, creatives, professionals and communities.',
      icon: Icons.groups_rounded,
    ),
    const BubbleCarouselItem(
      id: 'something_different',
      title: 'Something different',
      description: 'Give me experiences I wouldn’t normally find.',
      icon: Icons.auto_awesome_rounded,
    ),
  ];

  static const genders = <({String id, String label})>[
    (id: 'man', label: 'Man'),
    (id: 'woman', label: 'Woman'),
    (id: 'nonbinary', label: 'Non-binary'),
    (id: 'skip', label: 'Prefer not to say'),
  ];

  static const interestGroups = <InterestGroup>[
    InterestGroup(
      id: 'table',
      label: 'At the table',
      items: [
        (id: 'food', label: 'Food & flavour'),
        (id: 'cooking', label: 'Cooking'),
        (id: 'tea_coffee', label: 'Tea & coffee'),
        (id: 'wine', label: 'Wine'),
      ],
    ),
    InterestGroup(
      id: 'move',
      label: 'Move',
      items: [
        (id: 'cricket', label: 'Cricket'),
        (id: 'football', label: 'Football'),
        (id: 'badminton', label: 'Badminton'),
        (id: 'running', label: 'Running'),
        (id: 'gym', label: 'Gym'),
        (id: 'yoga', label: 'Yoga'),
      ],
    ),
    InterestGroup(
      id: 'culture',
      label: 'Culture',
      items: [
        (id: 'film', label: 'Film & series'),
        (id: 'music', label: 'Live music'),
        (id: 'books', label: 'Books'),
        (id: 'art', label: 'Art'),
        (id: 'travel', label: 'Travel'),
        (id: 'photography', label: 'Photography'),
      ],
    ),
    InterestGroup(
      id: 'build',
      label: 'Build',
      items: [
        (id: 'startups', label: 'Startups'),
        (id: 'tech', label: 'Tech'),
        (id: 'design', label: 'Design'),
        (id: 'business', label: 'Business'),
      ],
    ),
    InterestGroup(
      id: 'vibe',
      label: 'Vibe',
      items: [
        (id: 'gaming', label: 'Gaming'),
        (id: 'pets', label: 'Pets'),
        (id: 'nature', label: 'Nature'),
        (id: 'languages', label: 'Languages'),
        (id: 'board_games', label: 'Board games'),
      ],
    ),
  ];

  /// Flat list for lookups / legacy.
  static List<({String id, String label})> get interests => [
        for (final g in interestGroups) ...g.items,
      ];

  static const socialEnergies = <({String id, String label, String hint})>[
    (
      id: 'introverted',
      label: 'Introverted',
      hint: 'I prefer smaller groups or one-on-one conversations.',
    ),
    (
      id: 'ambiverted',
      label: 'Ambiverted',
      hint: 'I enjoy both. It depends on the moment.',
    ),
    (
      id: 'extroverted',
      label: 'Extroverted',
      hint: 'I love being around people. It gives me energy.',
    ),
  ];

  static const socialProof = <({String name, String city, String quote})>[
    (
      name: 'Ananya',
      city: 'Hyderabad',
      quote: 'I came for dinner. Left with three people I actually text.',
    ),
    (
      name: 'Rahul',
      city: 'Banjara Hills',
      quote: 'No awkward apps. Just a table and good timing.',
    ),
    (
      name: 'Meera',
      city: 'Jubilee Hills',
      quote: 'Felt curated, not random. That mattered.',
    ),
    (
      name: 'Dev',
      city: 'Gachibowli',
      quote: 'Finally a Friday that isn’t the same group chat.',
    ),
    (
      name: 'Sara',
      city: 'Madhapur',
      quote: 'Showed up alone. Didn’t feel alone for a second.',
    ),
    (
      name: 'Arjun',
      city: 'Hyderabad',
      quote: 'The matching is quiet but spot on.',
    ),
  ];

  static const countries = <CountryDial>[
    CountryDial(code: 'IN', name: 'India', dial: '+91', flag: '🇮🇳', minLen: 10, maxLen: 10),
    CountryDial(code: 'US', name: 'United States', dial: '+1', flag: '🇺🇸', minLen: 10, maxLen: 10),
    CountryDial(code: 'GB', name: 'United Kingdom', dial: '+44', flag: '🇬🇧', minLen: 10, maxLen: 11),
    CountryDial(code: 'AE', name: 'United Arab Emirates', dial: '+971', flag: '🇦🇪', minLen: 9, maxLen: 9),
    CountryDial(code: 'SG', name: 'Singapore', dial: '+65', flag: '🇸🇬', minLen: 8, maxLen: 8),
    CountryDial(code: 'JP', name: 'Japan', dial: '+81', flag: '🇯🇵', minLen: 10, maxLen: 11),
    CountryDial(code: 'AU', name: 'Australia', dial: '+61', flag: '🇦🇺', minLen: 9, maxLen: 9),
    CountryDial(code: 'DE', name: 'Germany', dial: '+49', flag: '🇩🇪', minLen: 10, maxLen: 12),
    CountryDial(code: 'CA', name: 'Canada', dial: '+1', flag: '🇨🇦', minLen: 10, maxLen: 10),
    CountryDial(code: 'FR', name: 'France', dial: '+33', flag: '🇫🇷', minLen: 9, maxLen: 9),
    CountryDial(code: 'IT', name: 'Italy', dial: '+39', flag: '🇮🇹', minLen: 9, maxLen: 10),
    CountryDial(code: 'ES', name: 'Spain', dial: '+34', flag: '🇪🇸', minLen: 9, maxLen: 9),
    CountryDial(code: 'NL', name: 'Netherlands', dial: '+31', flag: '🇳🇱', minLen: 9, maxLen: 9),
    CountryDial(code: 'ZA', name: 'South Africa', dial: '+27', flag: '🇿🇦', minLen: 9, maxLen: 9),
  ];
}
