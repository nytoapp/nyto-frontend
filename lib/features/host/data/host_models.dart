import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:nyto_app/core/api/api_client.dart';

int _int(Object? v, [int fallback = 0]) => v is int ? v : (v is num ? v.toInt() : int.tryParse('$v') ?? fallback);
List<String> _strings(Object? v) => v is List ? v.whereType<String>().toList() : const [];
Map<String, dynamic> _map(Object? v) => v is Map ? v.cast<String, dynamic>() : const {};
String _str(Object? v, [String fallback = '']) => v is String ? v : (v == null ? fallback : '$v');
DateTime _time(Object? v) => (v is String ? DateTime.tryParse(v)?.toLocal() : null) ?? DateTime.now();
List<Map<String, dynamic>> _list(Object? v) => v is List ? v.whereType<Map>().map((m) => m.cast<String, dynamic>()).toList() : const [];

enum HostTier { member, organizer }

/// SEATS: spots are bookable now. findCompany: free, people match first.
enum PlanMode {
  seats('SEATS'),
  findCompany('FIND_COMPANY');

  const PlanMode(this.wire);
  final String wire;

  static PlanMode parse(Object? raw) => raw == 'FIND_COMPANY' ? PlanMode.findCompany : PlanMode.seats;
}

/// What this user may host; mirrors the server's limits exactly.
@immutable
class HostProfile {
  const HostProfile({
    required this.tier,
    required this.clubName,
    required this.liveCount,
    required this.minSpots,
    required this.maxSpots,
    required this.maxPrice,
    required this.maxLivePlans,
    required this.poster,
    required this.minLeadMinutes,
    required this.maxLeadDays,
    required this.areas,
  });

  factory HostProfile.fromJson(Map<String, dynamic> j) {
    final limits = _map(j['limits']);
    return HostProfile(
      tier: j['tier'] == 'organizer' ? HostTier.organizer : HostTier.member,
      clubName: _map(j['club'])['name'] as String?,
      liveCount: _int(j['liveCount']),
      minSpots: _int(limits['minSpots'], 2),
      maxSpots: _int(limits['maxSpots'], 8),
      maxPrice: _int(limits['maxPrice'], 3000),
      maxLivePlans: _int(limits['maxLivePlans'], 3),
      poster: limits['poster'] == true,
      minLeadMinutes: _int(j['minLeadMinutes'], 120),
      maxLeadDays: _int(j['maxLeadDays'], 30),
      areas: _strings(j['areas']),
    );
  }

  final HostTier tier;
  final String? clubName;
  final int liveCount;
  final int minSpots;
  final int maxSpots;
  final int maxPrice;
  final int maxLivePlans;
  final bool poster;
  final int minLeadMinutes;
  final int maxLeadDays;
  final List<String> areas;

  bool get atLimit => liveCount >= maxLivePlans;
}

/// The wizard's answers, sent as one request.
@immutable
class HostPlanDraft {
  const HostPlanDraft({
    required this.category,
    required this.mode,
    required this.title,
    required this.description,
    required this.area,
    required this.venueName,
    required this.startsAt,
    required this.spots,
    required this.price,
    required this.coverImageUrl,
    this.dietary,
  });

  final String category;
  final PlanMode mode;
  final String title;
  final String? description;
  final String area;
  final String venueName;
  final DateTime startsAt;
  final int spots;
  final int price;
  final String? coverImageUrl;

  /// Wire value of what's served (dining only), e.g. VEGETARIAN.
  final String? dietary;

  Map<String, dynamic> toJson() => {
    'category': category,
    'mode': mode.wire,
    'title': title.trim(),
    if (description != null && description!.trim().isNotEmpty) 'description': description!.trim(),
    'area': area,
    'venueName': venueName.trim(),
    'startsAt': startsAt.toUtc().toIso8601String(),
    'spots': spots,
    'price': mode == PlanMode.findCompany ? 0 : price,
    if (coverImageUrl != null) 'coverImageUrl': coverImageUrl,
    if (dietary != null && category == 'dining') 'dietary': dietary,
  };
}

/// Whether guests can be checked in right now.
enum DoorState {
  notYet,
  open,
  closed;

  static DoorState parse(Object? v) => switch (v) {
    'open' => DoorState.open,
    'closed' => DoorState.closed,
    _ => DoorState.notYet,
  };
}

/// One plan in the Organizer view.
@immutable
class HostedPlanRow {
  const HostedPlanRow({
    required this.id,
    required this.title,
    required this.startsAt,
    required this.capacity,
    required this.price,
    required this.coverImageUrl,
    required this.category,
    required this.sold,
    required this.checkedIn,
    required this.door,
  });

  factory HostedPlanRow.fromJson(Map<String, dynamic> j) => HostedPlanRow(
    id: _str(j['id']),
    title: _str(j['title']),
    startsAt: _time(j['startsAt']),
    capacity: _int(j['capacity']),
    price: _int(j['price']),
    coverImageUrl: j['coverImageUrl'] as String?,
    category: _str(j['category']),
    sold: _int(j['sold']),
    checkedIn: _int(j['checkedIn']),
    door: DoorState.parse(j['door']),
  );

  final String id;
  final String title;
  final DateTime startsAt;
  final int capacity;
  final int price;
  final String? coverImageUrl;
  final String category;
  final int sold;
  final int checkedIn;
  final DoorState door;
}

/// The Organizer side of Profile.
@immutable
class HostOverview {
  const HostOverview({required this.tier, required this.club, required this.upcoming, required this.recent});

  factory HostOverview.fromJson(Map<String, dynamic> j) {
    final club = j['club'];
    return HostOverview(
      tier: j['tier'] == 'organizer' ? HostTier.organizer : HostTier.member,
      club: club is Map ? HostClub.fromJson(club.cast()) : null,
      upcoming: _list(j['upcoming']).map(HostedPlanRow.fromJson).toList(),
      recent: _list(j['recent']).map(HostedPlanRow.fromJson).toList(),
    );
  }

  final HostTier tier;
  final HostClub? club;
  final List<HostedPlanRow> upcoming;
  final List<HostedPlanRow> recent;

  bool get isEmpty => upcoming.isEmpty && recent.isEmpty;
}

@immutable
class HostClub {
  const HostClub({required this.id, required this.slug, required this.name, required this.followers});

  factory HostClub.fromJson(Map<String, dynamic> j) =>
      HostClub(id: _str(j['id']), slug: _str(j['slug']), name: _str(j['name']), followers: _int(j['followers']));

  final String id;
  final String slug;
  final String name;
  final int followers;
}

@immutable
class HostGuest {
  const HostGuest({
    required this.registrationId,
    required this.firstName,
    required this.verified,
    required this.seats,
    required this.checkedIn,
    this.ticketSent = false,
  });

  factory HostGuest.fromJson(Map<String, dynamic> j) => HostGuest(
    registrationId: _str(j['registrationId']),
    firstName: _str(j['firstName'], 'Guest'),
    verified: j['verified'] == true,
    seats: _int(j['seats'], 1),
    checkedIn: j['checkedIn'] == true,
    ticketSent: j['ticketSent'] == true,
  );

  final String registrationId;
  final String firstName;
  final bool verified;
  final int seats;
  final bool checkedIn;

  /// The host has sent this guest their ticket.
  final bool ticketSent;

  HostGuest copyWith({bool? checkedIn, bool? ticketSent}) => HostGuest(
    registrationId: registrationId,
    firstName: firstName,
    verified: verified,
    seats: seats,
    checkedIn: checkedIn ?? this.checkedIn,
    ticketSent: ticketSent ?? this.ticketSent,
  );

  HostGuest checkedInCopy() => copyWith(checkedIn: true);
}

/// A hosted plan's manage page: who is coming and the door.
@immutable
class HostedPlanDetail {
  const HostedPlanDetail({
    required this.row,
    required this.cancelled,
    required this.minGuests,
    required this.venueName,
    required this.area,
    required this.mode,
    required this.guests,
  });

  factory HostedPlanDetail.fromJson(Map<String, dynamic> j) {
    final p = _map(j['plan']);
    final guests = _list(j['guests']).map(HostGuest.fromJson).toList();
    return HostedPlanDetail(
      row: HostedPlanRow.fromJson({
        ...p,
        'sold': guests.fold<int>(0, (n, g) => n + g.seats),
        'checkedIn': guests.where((g) => g.checkedIn).fold<int>(0, (n, g) => n + g.seats),
        'door': j['door'],
      }),
      cancelled: p['cancelled'] == true,
      minGuests: _int(p['minGuests'], 2),
      venueName: _str(p['venueName']),
      area: p['area'] as String?,
      mode: PlanMode.parse(p['mode']),
      guests: guests,
    );
  }

  /// This plan with one guest's ticket marked as sent.
  HostedPlanDetail withTicketSent(String registrationId) =>
      _withGuests([for (final g in guests) g.registrationId == registrationId ? g.copyWith(ticketSent: true) : g]);

  /// This plan with one more guest checked in, totals included.
  HostedPlanDetail withCheckedIn(String registrationId) =>
      _withGuests([for (final g in guests) g.registrationId == registrationId ? g.checkedInCopy() : g]);

  HostedPlanDetail _withGuests(List<HostGuest> next) {
    final r = row;
    return HostedPlanDetail(
      row: HostedPlanRow(
        id: r.id,
        title: r.title,
        startsAt: r.startsAt,
        capacity: r.capacity,
        price: r.price,
        coverImageUrl: r.coverImageUrl,
        category: r.category,
        sold: r.sold,
        checkedIn: next.where((g) => g.checkedIn).fold<int>(0, (n, g) => n + g.seats),
        door: r.door,
      ),
      cancelled: cancelled,
      minGuests: minGuests,
      venueName: venueName,
      area: area,
      mode: mode,
      guests: next,
    );
  }

  final HostedPlanRow row;
  final bool cancelled;
  final int minGuests;
  final String venueName;
  final String? area;
  final PlanMode mode;
  final List<HostGuest> guests;
}

/// What the door said about one guest.
@immutable
class CheckInResult {
  const CheckInResult({required this.registrationId, required this.firstName, required this.seats, required this.alreadyCheckedIn});

  factory CheckInResult.fromJson(Map<String, dynamic> j) => CheckInResult(
    registrationId: _str(j['registrationId']),
    firstName: _str(j['firstName'], 'Guest'),
    seats: _int(j['seats'], 1),
    alreadyCheckedIn: j['alreadyCheckedIn'] == true,
  );

  final String registrationId;
  final String firstName;
  final int seats;
  final bool alreadyCheckedIn;
}

class HostRepository {
  const HostRepository(this._api);
  final ApiClient _api;
  static const _timeout = Duration(seconds: 12);

  Future<HostProfile> profile() async => HostProfile.fromJson(await _api.get('/host/profile', auth: true).timeout(_timeout));

  /// Publishes and returns the new plan's id.
  Future<String> publish(HostPlanDraft draft) async {
    final json = await _api.post('/host/plans', body: draft.toJson(), auth: true).timeout(_timeout);
    return _map(json['plan'])['id'] as String;
  }

  Future<HostOverview> overview() async => HostOverview.fromJson(await _api.get('/host/overview', auth: true).timeout(_timeout));

  Future<HostedPlanDetail> plan(String planId) async =>
      HostedPlanDetail.fromJson(await _api.get('/host/plans/${Uri.encodeComponent(planId)}', auth: true).timeout(_timeout));

  /// Checks a guest in by the code on their pass, or by tapping their name.
  Future<CheckInResult> checkIn(String planId, {String? code, String? registrationId}) async {
    assert((code == null) != (registrationId == null), 'pass exactly one');
    final json = await _api
        .post(
          '/host/plans/${Uri.encodeComponent(planId)}/check-in',
          body: {if (code != null) 'code': code.trim(), if (registrationId != null) 'registrationId': registrationId},
          auth: true,
        )
        .timeout(_timeout);
    return CheckInResult.fromJson(json);
  }

  /// Sends one guest their ticket: [media] is a `media://` upload of the host's.
  Future<void> sendTicket(String planId, {required String registrationId, required String media}) => _api
      .post('/host/plans/${Uri.encodeComponent(planId)}/tickets', body: {'registrationId': registrationId, 'media': media}, auth: true)
      .timeout(_timeout);

  /// The ticket the host sent a guest, to check it again.
  Future<Uint8List> sentTicket(String planId, String registrationId) async {
    final json = await _api
        .get('/host/plans/${Uri.encodeComponent(planId)}/tickets/${Uri.encodeComponent(registrationId)}', auth: true)
        .timeout(const Duration(seconds: 20));
    return base64Decode(json['data'] as String);
  }

  Future<void> cancel(String planId) => _api.delete('/host/plans/${Uri.encodeComponent(planId)}', auth: true).timeout(_timeout);
}

final hostRepository = HostRepository(apiClient);
