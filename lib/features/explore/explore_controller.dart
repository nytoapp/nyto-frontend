import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/auth/guest_session.dart';
import 'package:nyto_app/core/prefs/city_prefs.dart';
import 'package:nyto_app/core/theme/ds_tokens.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/explore/data/explore_repository.dart';
import 'package:nyto_app/features/explore/explore_format.dart';

/// State and actions for the Explore tab.
///
/// - Keeps showing the last good feed while a refresh runs; the skeleton
///   appears only on first load.
/// - Each request carries a sequence number, so a slow response for old
///   filters can never overwrite newer results.
class ExploreController extends ChangeNotifier {
  ExploreController({ExploreRepository? repository}) : _repo = repository ?? exploreRepository;

  final ExploreRepository _repo;

  ExploreFeed _feed = ExploreFeed.empty;
  ExploreFilters _filters = const ExploreFilters();
  String _city = LocationPrefs.launchCity;
  String _area = LocationPrefs.allAreas;
  bool _loading = true;
  bool _hasLoaded = false;
  String? _error;
  Position? _position;
  int _seq = 0;

  ExploreFeed get feed => _feed;
  ExploreFilters get filters => _filters;
  String get city => _city;
  String get area => _area;
  bool get isAllAreas => _area == LocationPrefs.allAreas;
  bool get loading => _loading;

  /// True only before the first successful load: show the skeleton.
  bool get showSkeleton => _loading && !_hasLoaded;
  String? get error => _error;
  Position? get position => _position;

  Future<void> init() async {
    _city = await LocationPrefs.loadCity();
    _area = await LocationPrefs.loadArea();
    _syncHomeArea(_area, onceThisLaunch: true);
    await refresh();
    _position = await UserPosition.lastKnown();
    notifyListeners();
  }

  Future<void> refresh() async {
    final seq = ++_seq;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final feed = await _repo.feed(city: _city, area: isAllAreas ? null : _area, filters: _filters);
      if (seq != _seq) return;
      _feed = feed;
      _hasLoaded = true;
    } on ApiException catch (e) {
      if (seq != _seq) return;
      _error = e.message;
    } catch (_) {
      if (seq != _seq) return;
      _error = 'We couldn’t reach NYTO. Check your connection and try again.';
    } finally {
      if (seq == _seq) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  Timer? _searchDebounce;

  /// Debounced so typing "badminton" sends one request, not nine.
  void setQuery(String raw) {
    final q = raw.trim();
    _searchDebounce?.cancel();
    if (q == _filters.query) return;
    _searchDebounce = Timer(Duration(milliseconds: q.isEmpty ? 0 : 350), () {
      _filters = _filters.copyWith(query: q);
      refresh();
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

  void selectCategory(DsCategory c) {
    if (c == _filters.category) return;
    _filters = _filters.copyWith(category: c);
    refresh();
  }

  void setFilters(ExploreFilters next) {
    if (next == _filters) return;
    _filters = next;
    refresh();
  }

  void clearFilters() => setFilters(const ExploreFilters());

  Future<void> setArea(String area) async {
    if (area == _area) return;
    _area = area;
    await LocationPrefs.saveArea(area);
    _syncHomeArea(area);
    await refresh();
  }

  static bool _syncedThisLaunch = false;

  /// Tells the server the area a member picked, so their group sees
  /// "From Madhapur". Best effort: a failure never blocks Explore.
  void _syncHomeArea(String area, {bool onceThisLaunch = false}) {
    // Browsing "All neighbourhoods" says nothing about home, so only a real
    // pick is sent and an earlier one is never wiped.
    if (GuestSession.isGuest || area == LocationPrefs.allAreas) return;
    if (onceThisLaunch) {
      if (_syncedThisLaunch) return;
      _syncedThisLaunch = true;
    }
    unawaited(authApi.updateMe({'homeArea': area}).then<void>((_) {}, onError: (Object _) {}));
  }


  /// Call after location permission is granted, to show travel times.
  Future<void> refreshPosition() async {
    _position = await UserPosition.lastKnown();
    notifyListeners();
  }
}
