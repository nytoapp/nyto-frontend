import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';

/// Data access for Explore. Screens depend on this, never on raw JSON.
class ExploreRepository {
  ExploreRepository(this._api);

  final ApiClient _api;

  static const _timeout = Duration(seconds: 10);

  Future<ExploreFeed> feed({required String city, String? area, ExploreFilters filters = const ExploreFilters()}) async {
    final json = await _api
        .get('/explore', auth: true, query: {'city': city, if (area != null && area.isNotEmpty) 'area': area, ...filters.toQuery()})
        .timeout(_timeout);
    return ExploreFeed.fromJson(json);
  }

  Future<PlanDetail> detail(PlanSource source, String id) async {
    final json = await _api.get('/explore/plans/${source.name}/${Uri.encodeComponent(id)}', auth: true).timeout(_timeout);
    return PlanDetail.fromJson(json);
  }

  Future<VenuePage> venue(String id) async {
    final json = await _api.get('/explore/venues/${Uri.encodeComponent(id)}', auth: true).timeout(_timeout);
    return VenuePage.fromJson(json);
  }
}

final exploreRepository = ExploreRepository(apiClient);
