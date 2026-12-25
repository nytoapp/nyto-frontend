import 'package:flutter/foundation.dart';
import 'package:nyto_app/core/api/api_client.dart';

String _str(Object? v, [String fallback = '']) => v is String ? v : (v == null ? fallback : '$v');
String? _strOrNull(Object? v) => v is String && v.trim().isNotEmpty ? v : null;
int _int(Object? v, [int fallback = 0]) => v is int ? v : (v is num ? v.toInt() : int.tryParse('$v') ?? fallback);
DateTime? _time(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
Map<String, dynamic> _map(Object? v) => v is Map ? v.cast<String, dynamic>() : const {};
List<String> _strings(Object? v) => v is List ? v.whereType<String>().toList() : const [];

/// One row in the Clubs directory.
@immutable
class ClubSummary {
  const ClubSummary({
    required this.id,
    required this.slug,
    required this.name,
    required this.tagline,
    required this.interests,
    required this.coverImageUrl,
    required this.verified,
    required this.followers,
    required this.following,
  });

  factory ClubSummary.fromJson(Map<String, dynamic> j) => ClubSummary(
    id: _str(j['id']),
    slug: _str(j['slug']),
    name: _str(j['name'], 'Club'),
    tagline: _strOrNull(j['tagline']),
    interests: _strings(j['interests']),
    coverImageUrl: _strOrNull(j['coverImageUrl']),
    verified: j['verified'] == true,
    followers: _int(j['followers']),
    following: j['following'] == true,
  );

  final String id;
  final String slug;
  final String name;
  final String? tagline;
  final List<String> interests;
  final String? coverImageUrl;
  final bool verified;
  final int followers;
  final bool following;

  /// The category used for colour and the fallback photo.
  String get category => interests.isEmpty ? '' : interests.first;
}

@immutable
class ClubStats {
  const ClubStats({required this.followers, required this.outingsHosted, required this.showUpPct});

  factory ClubStats.fromJson(Map<String, dynamic> j) => ClubStats(
    followers: _int(j['followers']),
    outingsHosted: _int(j['outingsHosted']),
    showUpPct: j['showUpPct'] == null ? null : _int(j['showUpPct']),
  );

  final int followers;
  final int outingsHosted;

  /// Null until enough guests have finished plans for it to mean anything.
  final int? showUpPct;
}

@immutable
class ClubNextPlan {
  const ClubNextPlan({
    required this.id,
    required this.title,
    required this.startsAt,
    required this.venueName,
    required this.coverImageUrl,
    required this.price,
  });

  factory ClubNextPlan.fromJson(Map<String, dynamic> j) => ClubNextPlan(
    id: _str(j['id']),
    title: _str(j['title']),
    startsAt: _time(j['startsAt']) ?? DateTime.now(),
    venueName: _str(j['venueName']),
    coverImageUrl: _strOrNull(j['coverImageUrl']),
    price: _int(j['price']),
  );

  final String id;
  final String title;
  final DateTime startsAt;
  final String venueName;
  final String? coverImageUrl;
  final int price;
}

/// A club's full page.
@immutable
class ClubProfile {
  const ClubProfile({
    required this.summary,
    required this.description,
    required this.stats,
    required this.gallery,
    required this.latestUpdate,
    required this.latestUpdateAt,
    required this.nextPlan,
  });

  factory ClubProfile.fromJson(Map<String, dynamic> j) {
    final update = _map(j['latestUpdate']);
    final stats = ClubStats.fromJson(_map(j['stats']));
    return ClubProfile(
      summary: ClubSummary.fromJson({...j, 'followers': stats.followers}),
      description: _strOrNull(j['description']),
      stats: stats,
      gallery: _strings(j['gallery']),
      latestUpdate: _strOrNull(update['body']),
      latestUpdateAt: _time(update['at']),
      nextPlan: j['nextPlan'] is Map ? ClubNextPlan.fromJson(_map(j['nextPlan'])) : null,
    );
  }

  final ClubSummary summary;
  final String? description;
  final ClubStats stats;
  final List<String> gallery;
  final String? latestUpdate;
  final DateTime? latestUpdateAt;
  final ClubNextPlan? nextPlan;
}

/// A venue in the Clubs & venues directory.
@immutable
class VenueSummary {
  const VenueSummary({required this.id, required this.name, this.area, this.cuisine, this.coverImageUrl, this.upcoming = 0});

  factory VenueSummary.fromJson(Map<String, dynamic> j) => VenueSummary(
    id: _str(j['id']),
    name: _str(j['name'], 'Venue'),
    area: _strOrNull(j['area']),
    cuisine: _strOrNull(j['cuisine']),
    coverImageUrl: _strOrNull(j['coverImageUrl']),
    upcoming: _int(j['upcoming']),
  );

  final String id;
  final String name;
  final String? area;
  final String? cuisine;
  final String? coverImageUrl;
  final int upcoming;
}

class ClubsRepository {
  const ClubsRepository(this._api);
  final ApiClient _api;
  static const _timeout = Duration(seconds: 12);

  Future<List<ClubSummary>> list() async {
    final json = await _api.get('/clubs', auth: true).timeout(_timeout);
    final rows = json['clubs'];
    return rows is List ? rows.whereType<Map>().map((m) => ClubSummary.fromJson(m.cast())).toList() : const [];
  }

  Future<List<VenueSummary>> venues() async {
    final json = await _api.get('/explore/venues', auth: false).timeout(_timeout);
    final rows = json['venues'];
    return rows is List ? rows.whereType<Map>().map((m) => VenueSummary.fromJson(m.cast())).toList() : const [];
  }

  Future<ClubProfile> profile(String idOrSlug) async {
    final json = await _api.get('/clubs/${Uri.encodeComponent(idOrSlug)}', auth: true).timeout(_timeout);
    return ClubProfile.fromJson(_map(json['club']));
  }

  /// Returns the new follower count.
  Future<int> setFollowing(String clubId, {required bool follow}) async {
    final path = '/clubs/${Uri.encodeComponent(clubId)}/follow';
    final json = await (follow ? _api.put(path, auth: true) : _api.delete(path, auth: true)).timeout(_timeout);
    return _int(json['followers']);
  }
}

final clubsRepository = ClubsRepository(apiClient);
