import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/theme/ds_tokens.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';

/// What kind of spare it is. Each kind asks only what it needs.
enum SpareKind {
  movie('MOVIE', 'Movie ticket', 'Spare ticket', LucideIcons.clapperboard, DsCategory.movies),
  sports('SPORTS', 'Game spot', 'Open spot', LucideIcons.trophy, DsCategory.sports),
  dining('DINING', 'Table seat', 'Free seat', LucideIcons.utensils, DsCategory.dining);

  const SpareKind(this.api, this.label, this.unit, this.icon, this.category);

  final String api;
  final String label;

  /// One of the things on offer: "Spare ticket", "Open spot", "Free seat".
  final String unit;
  final IconData icon;
  final DsCategory category;

  String get photo => category.fallbackPhoto;

  String units(int n) => switch (this) {
    SpareKind.movie => n == 1 ? '1 ticket' : '$n tickets',
    SpareKind.sports => n == 1 ? '1 spot' : '$n spots',
    SpareKind.dining => n == 1 ? '1 seat' : '$n seats',
  };

  static SpareKind fromApi(Object? v) => SpareKind.values.firstWhere((k) => k.api == v, orElse: () => SpareKind.sports);
}

enum SpareState {
  open,
  full,
  closed,
  cancelled;

  static SpareState fromApi(Object? v) => switch (v) {
    'FULL' => SpareState.full,
    'CLOSED' => SpareState.closed,
    'CANCELLED' => SpareState.cancelled,
    _ => SpareState.open,
  };
}

class SpareClaimer {
  const SpareClaimer(this.firstName, this.count);
  final String firstName;
  final int count;
}

class Spare {
  const Spare({
    required this.id,
    required this.kind,
    required this.title,
    required this.venueName,
    required this.area,
    required this.lat,
    required this.lng,
    required this.startsAt,
    required this.spots,
    required this.spotsLeft,
    required this.pricePerSpot,
    required this.faceValue,
    required this.seats,
    required this.note,
    required this.state,
    required this.posterName,
    required this.posterVerified,
    required this.distanceKm,
    required this.hasTicket,
    required this.ticketUnlocksAt,
    required this.ticketReady,
    required this.isPoster,
    required this.claimedCount,
    required this.claimers,
  });

  final String id;
  final SpareKind kind;
  final String title;
  final String venueName;
  final String? area;
  final double? lat;
  final double? lng;
  final DateTime startsAt;
  final int spots;
  final int spotsLeft;

  /// 0 is free; null means everyone splits the bill.
  final int? pricePerSpot;
  final int? faceValue;

  /// Seat numbers, shown only to the poster and whoever claimed.
  final String? seats;
  final String? note;
  final SpareState state;
  final String posterName;
  final bool posterVerified;
  final double? distanceKm;
  final bool hasTicket;
  final DateTime? ticketUnlocksAt;
  final bool ticketReady;
  final bool isPoster;
  final int claimedCount;
  final List<SpareClaimer> claimers;

  bool get claimed => claimedCount > 0;
  bool get hasPoint => lat != null && lng != null;
  bool get canClaim => state == SpareState.open && !isPoster && !claimed;

  PlanLocation? get location => hasPoint ? PlanLocation(lat!, lng!) : null;

  String get place => area == null || area!.isEmpty ? venueName : '$venueName · $area';

  String get priceLabel => switch (pricePerSpot) {
    null => 'Split the bill',
    0 => 'Free',
    final p => '₹$p each',
  };

  /// Beyond this the member is out of town; a distance would only be noise.
  static const double nearbyKm = 60;

  /// Distance worth showing: known and within reach of the city.
  double? get nearbyKmValue => distanceKm != null && distanceKm! <= nearbyKm ? distanceKm : null;

  /// "1.2 km" / "800 m"; null when unknown or out of town.
  String? get distanceLabel {
    final d = nearbyKmValue;
    if (d == null) return null;
    if (d < 1) return '${(d * 1000 / 50).round() * 50} m';
    return d < 10 ? '${d.toStringAsFixed(1)} km' : '${d.round()} km';
  }

  /// Actions answer without a position, so they carry no distance; keep ours.
  Spare withDistance(double? km) => Spare(
    id: id,
    kind: kind,
    title: title,
    venueName: venueName,
    area: area,
    lat: lat,
    lng: lng,
    startsAt: startsAt,
    spots: spots,
    spotsLeft: spotsLeft,
    pricePerSpot: pricePerSpot,
    faceValue: faceValue,
    seats: seats,
    note: note,
    state: state,
    posterName: posterName,
    posterVerified: posterVerified,
    distanceKm: km,
    hasTicket: hasTicket,
    ticketUnlocksAt: ticketUnlocksAt,
    ticketReady: ticketReady,
    isPoster: isPoster,
    claimedCount: claimedCount,
    claimers: claimers,
  );

  factory Spare.fromJson(Map<String, dynamic> j) {
    final poster = (j['poster'] as Map?)?.cast<String, dynamic>() ?? const {};
    return Spare(
      id: j['id'] as String,
      kind: SpareKind.fromApi(j['kind']),
      title: j['title'] as String? ?? '',
      venueName: j['venueName'] as String? ?? '',
      area: j['area'] as String?,
      lat: (j['lat'] as num?)?.toDouble(),
      lng: (j['lng'] as num?)?.toDouble(),
      startsAt: DateTime.parse(j['startsAt'] as String).toLocal(),
      spots: (j['spots'] as num?)?.toInt() ?? 1,
      spotsLeft: (j['spotsLeft'] as num?)?.toInt() ?? 0,
      pricePerSpot: (j['pricePerSpot'] as num?)?.toInt(),
      faceValue: (j['faceValue'] as num?)?.toInt(),
      seats: j['seats'] as String?,
      note: j['note'] as String?,
      state: SpareState.fromApi(j['status']),
      posterName: poster['firstName'] as String? ?? 'A NYTO member',
      posterVerified: poster['verified'] == true,
      distanceKm: (j['distanceKm'] as num?)?.toDouble(),
      hasTicket: j['hasTicket'] == true,
      ticketUnlocksAt: j['ticketUnlocksAt'] == null ? null : DateTime.parse(j['ticketUnlocksAt'] as String).toLocal(),
      ticketReady: j['ticketReady'] == true,
      isPoster: j['isPoster'] == true,
      claimedCount: (j['claimedCount'] as num?)?.toInt() ?? 0,
      claimers: [
        for (final c in (j['claimers'] as List? ?? const []).cast<Map>())
          SpareClaimer(c['firstName'] as String? ?? 'A member', (c['count'] as num?)?.toInt() ?? 1),
      ],
    );
  }
}

/// What a member is posting. Movie fields are required only for movies.
class SpareDraft {
  SpareDraft({
    required this.kind,
    required this.title,
    required this.venueName,
    required this.startsAt,
    required this.spots,
    this.area,
    this.lat,
    this.lng,
    this.pricePerSpot,
    this.faceValue,
    this.seats,
    this.note,
    this.ticketBase64,
    this.ticketMime,
  });

  final SpareKind kind;
  final String title;
  final String venueName;
  final DateTime startsAt;
  final int spots;
  final String? area;
  final double? lat;
  final double? lng;
  final int? pricePerSpot;
  final int? faceValue;
  final String? seats;
  final String? note;
  final String? ticketBase64;
  final String? ticketMime;

  Map<String, dynamic> toJson() => {
    'kind': kind.api,
    'title': title,
    'venueName': venueName,
    'startsAt': startsAt.toUtc().toIso8601String(),
    'spots': spots,
    if (area != null && area!.isNotEmpty) 'area': area,
    if (lat != null && lng != null) ...{'lat': lat, 'lng': lng},
    'pricePerSpot': pricePerSpot,
    if (kind == SpareKind.movie) ...{'faceValue': faceValue, 'seats': seats},
    if (note != null && note!.isNotEmpty) 'note': note,
    if (ticketBase64 != null) ...{'ticketImage': ticketBase64, 'ticketMime': ticketMime},
  };
}
