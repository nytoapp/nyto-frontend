import 'dart:convert';
import 'dart:typed_data';

import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/features/spares/data/spare_models.dart';

/// Spare spots API. Screens depend on this, never on raw JSON.
class SpareRepository {
  SpareRepository(this._api);

  final ApiClient _api;

  static const _timeout = Duration(seconds: 12);

  Map<String, String> _at(double? lat, double? lng) =>
      lat == null || lng == null ? const {} : {'lat': lat.toStringAsFixed(5), 'lng': lng.toStringAsFixed(5)};

  Future<List<Spare>> nearby({double? lat, double? lng}) async {
    final json = await _api.get('/spares', auth: true, query: _at(lat, lng)).timeout(_timeout);
    return [for (final s in (json['spares'] as List? ?? const []).cast<Map>()) Spare.fromJson(s.cast<String, dynamic>())];
  }

  Future<Spare> detail(String id, {double? lat, double? lng}) async {
    final json = await _api.get('/spares/${Uri.encodeComponent(id)}', auth: true, query: _at(lat, lng)).timeout(_timeout);
    return Spare.fromJson((json['spare'] as Map).cast<String, dynamic>());
  }

  Future<({List<Spare> posted, List<Spare> claimed})> mine() async {
    final json = await _api.get('/spares/mine', auth: true).timeout(_timeout);
    List<Spare> read(Object? v) => [for (final s in (v as List? ?? const []).cast<Map>()) Spare.fromJson(s.cast<String, dynamic>())];
    return (posted: read(json['posted']), claimed: read(json['claimed']));
  }

  Future<Spare> create(SpareDraft draft) async {
    final json = await _api.post('/spares', auth: true, body: draft.toJson()).timeout(const Duration(seconds: 30));
    return Spare.fromJson((json['spare'] as Map).cast<String, dynamic>());
  }

  Future<Spare> claim(String id, int count) async {
    final json = await _api.post('/spares/${Uri.encodeComponent(id)}/claim', auth: true, body: {'count': count}).timeout(_timeout);
    return Spare.fromJson((json['spare'] as Map).cast<String, dynamic>());
  }

  Future<Spare> unclaim(String id) async {
    final json = await _api.delete('/spares/${Uri.encodeComponent(id)}/claim', auth: true).timeout(_timeout);
    return Spare.fromJson((json['spare'] as Map).cast<String, dynamic>());
  }

  Future<Spare> cancel(String id) async {
    final json = await _api.delete('/spares/${Uri.encodeComponent(id)}', auth: true).timeout(_timeout);
    return Spare.fromJson((json['spare'] as Map).cast<String, dynamic>());
  }

  Future<Uint8List> ticket(String id) async {
    final json = await _api.get('/spares/${Uri.encodeComponent(id)}/ticket', auth: true).timeout(const Duration(seconds: 20));
    return base64Decode(json['data'] as String);
  }

  Future<void> report(String id, String reason) async {
    await _api.post('/spares/${Uri.encodeComponent(id)}/report', auth: true, body: {'reason': reason}).timeout(_timeout);
  }

  /// A pasted Google Maps link → a map point. Resolved on the server so short
  /// share links work too.
  Future<({double lat, double lng})> resolveLink(String url) async {
    final json = await _api.post('/spares/resolve-link', auth: true, body: {'url': url}).timeout(const Duration(seconds: 15));
    final p = (json['point'] as Map).cast<String, dynamic>();
    return (lat: (p['lat'] as num).toDouble(), lng: (p['lng'] as num).toDouble());
  }
}

final spareRepository = SpareRepository(apiClient);
