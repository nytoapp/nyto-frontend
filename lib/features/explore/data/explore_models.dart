import 'package:flutter/foundation.dart';
import 'package:nyto_app/core/theme/ds_tokens.dart';

/// Typed models for the Explore feed (`GET /explore`) and plan detail
/// (`GET /explore/plans/:source/:id`). Parsing is defensive: a malformed
/// field falls back to a safe default and never throws, so one bad plan
/// cannot break the feed.

enum PlanSource { table, meetup }

enum PlanHostType {
  nytoOriginal('NYTO_ORIGINAL', 'NYTO Original'),
  community('COMMUNITY', 'Community'),
  venue('VENUE', 'Venue'),
  member('MEMBER', 'Hosted by a member');

  const PlanHostType(this.wire, this.label);
  final String wire;
  final String label;

  static PlanHostType parse(Object? v) => values.firstWhere((e) => e.wire == v, orElse: () => PlanHostType.nytoOriginal);
}

enum PlanAudience {
  open('OPEN', 'Open to all'),
  solo('SOLO', 'Solo'),
  couples('COUPLES', 'Couples'),
  womenLed('WOMEN_LED', 'Women-led');

  const PlanAudience(this.wire, this.label);
  final String wire;
  final String label;

  static PlanAudience parse(Object? v) => values.firstWhere((e) => e.wire == v, orElse: () => PlanAudience.open);
}

/// API identifiers for categories ("All" has none).
extension DsCategoryApi on DsCategory {
  String? get apiId => switch (this) {
    DsCategory.all => null,
    DsCategory.dining => 'dining',
    DsCategory.sports => 'sports',
    DsCategory.movies => 'movies',
    DsCategory.games => 'games',
    DsCategory.music => 'music',
    DsCategory.work => 'work',
  };

  /// Bundled photo used when a plan has no cover of its own.
  String get fallbackPhoto => switch (this) {
    DsCategory.all || DsCategory.dining => 'asset://explore/dining_supper.jpg',
    DsCategory.sports => 'asset://explore/sports_stadium.jpg',
    DsCategory.movies => 'asset://explore/movies_cinema.jpg',
    DsCategory.games => 'asset://explore/board_games.jpg',
    DsCategory.music => 'asset://explore/music_live.jpg',
    DsCategory.work => 'asset://explore/work_cafe.jpg',
  };

  static DsCategory fromApi(Object? id) =>
      DsCategory.values.firstWhere((c) => c.apiId != null && c.apiId == id, orElse: () => DsCategory.dining);
}

@immutable
class PlanLocation {
  const PlanLocation(this.lat, this.lng);
  final double lat;
  final double lng;
}

@immutable
class PlanCommunity {
  const PlanCommunity({required this.id, required this.name});
  final String id;
  final String name;
}

/// How a plan can be booked: `open` = solo, duo or squad; `couple` = one
/// couple (2 seats); `solo` = one seat only.
enum PartyStyle {
  open,
  couple,
  solo;

  static PartyStyle parse(Object? v) => switch (v) {
    'couple' => PartyStyle.couple,
    'solo' => PartyStyle.solo,
    _ => PartyStyle.open,
  };
}

/// A group offer: a party of at least [minSeats] gets [pct]% off.
@immutable
class GroupOffer {
  const GroupOffer(this.minSeats, this.pct);
  final int minSeats;
  final int pct;
}

/// The booking choices the server will accept for one plan right now.
/// Sent with every card, so the app never offers a choice it would refuse.
@immutable
class PartyOptions {
  const PartyOptions({
    required this.style,
    required this.maxSeats,
    required this.canLockPrivately,
    required this.privateHoldFee,
    required this.groupOffers,
  });

  /// Used when an older server sends no options: solo only.
  static const fallback = PartyOptions(style: PartyStyle.solo, maxSeats: 1, canLockPrivately: false, privateHoldFee: 0, groupOffers: []);

  final PartyStyle style;
  final int maxSeats;
  final bool canLockPrivately;
  final int privateHoldFee;

  /// Largest threshold first.
  final List<GroupOffer> groupOffers;

  /// The best offer a party of [seats] qualifies for, as a percentage.
  int offerPctFor(int seats) {
    for (final o in groupOffers) {
      if (seats >= o.minSeats) return o.pct;
    }
    return 0;
  }

  factory PartyOptions.fromJson(Object? json) {
    if (json is! Map) return fallback;
    final offers = <GroupOffer>[
      if (json['groupOffers'] case final List list)
        for (final o in list)
          if (o is Map && _int(o['minSeats']) != null && _int(o['pct']) != null) GroupOffer(_int(o['minSeats'])!, _int(o['pct'])!),
    ]..sort((a, b) => b.minSeats.compareTo(a.minSeats));
    return PartyOptions(
      style: PartyStyle.parse(json['style']),
      maxSeats: (_int(json['maxSeats']) ?? 1).clamp(0, 99),
      canLockPrivately: json['canLockPrivately'] == true,
      privateHoldFee: _int(json['privateHoldFee']) ?? 0,
      groupOffers: List.unmodifiable(offers),
    );
  }
}

/// One plan card in the Explore feed.
String? _capitalised(String? s) => s == null || s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

@immutable
class PlanCard {
  const PlanCard({
    required this.id,
    required this.source,
    required this.category,
    required this.hostType,
    required this.audience,
    required this.title,
    required this.subtitle,
    required this.startsAt,
    required this.bookingOpensAt,
    required this.area,
    required this.city,
    required this.venueName,
    required this.location,
    required this.coverImageUrl,
    required this.price,
    required this.priceUnit,
    required this.paymentNote,
    required this.capacity,
    required this.taken,
    required this.minGuests,
    required this.guestInitials,
    required this.community,
    this.party = PartyOptions.fallback,
    this.findCompany = false,
    this.hostName,
    this.hostedByMe = false,
  });

  final String id;
  final PlanSource source;
  final DsCategory category;
  final PlanHostType hostType;
  final PlanAudience audience;
  final String title;
  final String? subtitle;
  final DateTime startsAt;
  final DateTime? bookingOpensAt;
  final String? area;
  final String city;
  final String venueName;
  final PlanLocation? location;
  final String? coverImageUrl;

  /// INR per spot, before tax. 0 means free.
  final int price;
  final String priceUnit;
  final String? paymentNote;
  final int capacity;
  final int taken;
  final int minGuests;
  final List<String> guestInitials;
  final PlanCommunity? community;
  final PartyOptions party;

  /// The signed-in viewer hosts this plan.
  final bool hostedByMe;

  /// Free plan where people match first and book seats together later.
  final bool findCompany;

  /// First name of the member hosting it; null for NYTO, venue and club plans.
  final String? hostName;

  int get spotsLeft => (capacity - taken).clamp(0, capacity);
  bool get isFree => price == 0;
  bool get crowdConfirmed => taken >= minGuests;
  String get photo => coverImageUrl ?? category.fallbackPhoto;

  /// Neighbourhood plus city, e.g. "Jubilee Hills, Hyderabad".
  String get place => area == null ? city : '$area, $city';

  /// "Venue · Area, City", skipping whatever is missing.
  String whereLine([String separator = ' · ']) => [venueName, place].where((s) => s.trim().isNotEmpty).join(separator);

  /// Badge text, e.g. "★ NYTO Original" or "Venue · SkyDeck Sports Collective".
  String get badge {
    final c = community;
    return switch (hostType) {
      PlanHostType.nytoOriginal => audience == PlanAudience.womenLed ? '★ NYTO Original · Women-led' : '★ NYTO Original',
      PlanHostType.member => hostName == null ? 'Member plan' : 'Hosted by ${hostName!}',
      PlanHostType.venue => c == null ? 'Venue host' : 'Venue · ${c.name}',
      PlanHostType.community => c == null ? 'Community' : c.name,
    };
  }

  factory PlanCard.fromJson(Map<String, dynamic> j) {
    final loc = j['location'];
    final community = j['community'];
    return PlanCard(
      id: _str(j['id']) ?? '',
      source: j['source'] == 'meetup' ? PlanSource.meetup : PlanSource.table,
      category: DsCategoryApi.fromApi(j['category']),
      hostType: PlanHostType.parse(j['hostType']),
      audience: PlanAudience.parse(j['audience']),
      title: _str(j['title']) ?? 'Untitled plan',
      subtitle: _str(j['subtitle']),
      startsAt: _date(j['startsAt']) ?? DateTime.now(),
      bookingOpensAt: _date(j['bookingOpensAt']),
      area: _str(j['area']),
      city: _str(j['city']) ?? 'Hyderabad',
      venueName: _str(j['venueName']) ?? '',
      location: loc is Map && loc['lat'] is num && loc['lng'] is num
          ? PlanLocation((loc['lat'] as num).toDouble(), (loc['lng'] as num).toDouble())
          : null,
      coverImageUrl: _str(j['coverImageUrl']),
      price: _int(j['price']) ?? 0,
      priceUnit: _str(j['priceUnit']) ?? 'seat',
      paymentNote: _str(j['paymentNote']),
      capacity: _int(j['capacity']) ?? 0,
      taken: _int(j['taken']) ?? 0,
      minGuests: _int(j['minGuests']) ?? 1,
      guestInitials: _strings(j['guestInitials']),
      community: community is Map && community['id'] is String
          ? PlanCommunity(id: community['id'] as String, name: _str(community['name']) ?? '')
          : null,
      party: PartyOptions.fromJson(j['party']),
      findCompany: j['mode'] == 'FIND_COMPANY',
      hostName: _capitalised(_str(j['hostName'])),
      hostedByMe: j['hostedByMe'] == true,
    );
  }
}

/// Plan card plus the detail-only fields.
@immutable
class PlanDetail {
  const PlanDetail({
    required this.card,
    required this.description,
    required this.photoUrls,
    required this.arrivalNote,
    required this.dressCode,
    required this.inclusions,
    required this.address,
    this.myPass,
    this.hostedByMe = false,
  });

  final PlanCard card;

  /// The viewer is this plan's host: they manage it instead of booking it.
  final bool hostedByMe;

  /// The viewer's own pass for this plan, when they're going.
  final MyPass? myPass;
  final String? description;
  final List<String> photoUrls;
  final String? arrivalNote;
  final String? dressCode;
  final List<String> inclusions;
  final String? address;

  /// Gallery photos, never empty.
  List<String> get gallery => photoUrls.isEmpty ? [card.photo] : photoUrls;

  factory PlanDetail.fromJson(Map<String, dynamic> j) => PlanDetail(
    card: PlanCard.fromJson(j),
    description: _str(j['description']),
    photoUrls: _strings(j['photoUrls']),
    arrivalNote: _str(j['arrivalNote']),
    dressCode: _str(j['dressCode']),
    inclusions: _strings(j['inclusions']),
    address: _str(j['address']),
    myPass: MyPass.fromJson(j['myPass']),
    hostedByMe: j['hostedByMe'] == true,
  );
}

@immutable
class MyPass {
  const MyPass({required this.id, required this.code, required this.seats});
  final String id;
  final String? code;
  final int seats;

  static MyPass? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    if (id is! String || id.isEmpty) return null;
    final code = raw['code'];
    final seats = raw['seats'];
    return MyPass(id: id, code: code is String && code.isNotEmpty ? code : null, seats: seats is int ? seats : 1);
  }
}

@immutable
class ExploreFeed {
  const ExploreFeed({required this.instant, required this.open, required this.comingSoon, this.featured, this.forYou = const []});

  static const empty = ExploreFeed(instant: [], open: [], comingSoon: []);

  /// The one plan worth a hero slot. Only set while browsing (no search or filters).
  final PlanCard? featured;

  /// Picked from the viewer's sign-up interests. Empty while searching or filtering.
  final List<PlanCard> forYou;
  final List<PlanCard> instant;
  final List<PlanCard> open;
  final List<PlanCard> comingSoon;

  bool get isEmpty => featured == null && instant.isEmpty && open.isEmpty && comingSoon.isEmpty;

  factory ExploreFeed.fromJson(Map<String, dynamic> j) {
    List<PlanCard> list(Object? v) => (v is List ? v : const [])
        .whereType<Map<String, dynamic>>()
        .map(PlanCard.fromJson)
        .where((p) => p.id.isNotEmpty)
        .toList(growable: false);
    final f = j['featured'];
    final featured = f is Map<String, dynamic> ? PlanCard.fromJson(f) : null;
    return ExploreFeed(
      instant: list(j['instant']),
      open: list(j['open']),
      comingSoon: list(j['comingSoon']),
      featured: featured != null && featured.id.isNotEmpty ? featured : null,
      forYou: list(j['forYou']),
    );
  }
}

// ── Filters ─────────────────────────────────────────────────────────────────

enum DayFilter {
  today('today', 'Today'),
  next3('next3', 'Next 2–3 days'),
  weekend('weekend', 'This weekend');

  const DayFilter(this.wire, this.label);
  final String wire;
  final String label;
}

enum PriceFilter {
  free('free', 'Free / match first'),
  under500('under500', 'Under ₹500'),
  mid('500to1000', '₹500 – ₹1,000'),
  over1000('over1000', 'Over ₹1,000');

  const PriceFilter(this.wire, this.label);
  final String wire;
  final String label;
}

@immutable
class ExploreFilters {
  const ExploreFilters({this.category = DsCategory.all, this.day, this.price, this.audience, this.hostType, this.query = ''});

  final DsCategory category;

  /// Free-text search, already trimmed. Empty means no search.
  final String query;
  final DayFilter? day;
  final PriceFilter? price;
  final PlanAudience? audience;
  final PlanHostType? hostType;

  bool get hasSecondary => day != null || price != null || audience != null || hostType != null;

  bool get isSearching => query.isNotEmpty;

  ExploreFilters copyWith({
    DsCategory? category,
    DayFilter? Function()? day,
    PriceFilter? Function()? price,
    PlanAudience? Function()? audience,
    PlanHostType? Function()? hostType,
    String? query,
  }) => ExploreFilters(
    query: query ?? this.query,
    category: category ?? this.category,
    day: day != null ? day() : this.day,
    price: price != null ? price() : this.price,
    audience: audience != null ? audience() : this.audience,
    hostType: hostType != null ? hostType() : this.hostType,
  );

  ExploreFilters clearSecondary() => ExploreFilters(category: category, query: query);

  Map<String, String> toQuery() => {
    if (category.apiId != null) 'category': category.apiId!,
    if (day != null) 'day': day!.wire,
    if (price != null) 'price': price!.wire,
    if (audience != null) 'audience': audience!.wire,
    if (hostType != null) 'hostType': hostType!.wire,
    if (query.isNotEmpty) 'q': query,
  };

  @override
  bool operator ==(Object other) =>
      other is ExploreFilters &&
      other.category == category &&
      other.day == day &&
      other.price == price &&
      other.audience == audience &&
      other.hostType == hostType &&
      other.query == query;

  @override
  int get hashCode => Object.hash(category, day, price, audience, hostType, query);
}

// Tolerant readers: wrong types become null instead of throwing.
DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
String? _str(Object? v) => v is String && v.isNotEmpty ? v : null;
int? _int(Object? v) => v is num ? v.round() : null;
List<String> _strings(Object? v) => v is List ? v.whereType<String>().toList(growable: false) : const [];
