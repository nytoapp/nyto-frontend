import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';

/// Presentation helpers for Explore. Pure functions, so they're easy to test.
abstract final class ExploreFormat {
  /// "Thu, 10 Dec · 8:00 PM"
  static String when(DateTime d) => '${NytoFormat.dayDate(d)} · ${time(d)}';

  /// "8:00 PM"
  static String time(DateTime d) {
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    return '$h:$m\u00A0${d.hour < 12 ? 'AM' : 'PM'}';
  }

  /// "Opens in 10h", "Opens in 2d", "Opens in 25 min", "Open now".
  static String opensIn(DateTime opensAt, DateTime now) {
    final d = opensAt.difference(now);
    if (d.isNegative || d.inMinutes < 1) return 'Open now';
    if (d.inMinutes < 60) return 'Opens in ${d.inMinutes} min';
    if (d.inHours < 48) return 'Opens in ${d.inHours}h';
    return 'Opens in ${d.inDays}d';
  }

  /// "₹1,199" or "Free".
  static String price(PlanCard p) => p.isFree ? 'Free' : NytoFormat.inr(p.price);

  /// "12 left" — compact form for tight rows.
  static String leftShort(PlanCard p) => '${p.spotsLeft} left';

  /// What one price buys, as shown after it: "spot" or "pass".
  static String unit(PlanCard p) => p.priceUnit == 'pass' ? 'pass' : 'spot';

  /// "2 spots left" / "1 spot left" / "6 passes left".
  static String spotsLeft(PlanCard p) {
    final n = p.spotsLeft;
    final pass = p.priceUnit == 'pass';
    final noun = n == 1 ? (pass ? 'pass' : 'spot') : (pass ? 'passes' : 'spots');
    return '$n $noun left';
  }

  /// "✓ Crowd confirmed (5/4 min)" or "Crowd goal: 2/4 needed".
  static String crowd(PlanCard p) => p.crowdConfirmed ? '✓ Confirmed · ${p.taken} going' : '${p.minGuests - p.taken} more to confirm';
}

/// Rough travel-time estimates. They're only shown with a "~", so a simple
/// model is honest enough: straight-line distance × road-detour factor,
/// average city speed, plus pickup time for a cab.
abstract final class TravelEstimate {
  static const _detour = 1.35;
  static const _cabKmh = 22.0;
  static const _cabPickupMin = 4;
  static const _walkKmh = 4.8;

  static double distanceKm(double lat1, double lng1, double lat2, double lng2) {
    const r = 6371.0;
    double rad(double d) => d * math.pi / 180;
    final dLat = rad(lat2 - lat1);
    final dLng = rad(lng2 - lng1);
    final a = math.pow(math.sin(dLat / 2), 2) + math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.pow(math.sin(dLng / 2), 2);
    return 2 * r * math.asin(math.sqrt(a));
  }

  static int cabMinutes(double km) => (km * _detour / _cabKmh * 60).round() + _cabPickupMin;

  static int walkMinutes(double km) => (km * _detour / _walkKmh * 60).round();
}

/// The phone's last known position, if location is already allowed. Never
/// prompts; the Explore screen asks for permission with its own explainer.
class UserPosition {
  UserPosition._();

  static Position? _cached;
  static DateTime? _at;

  static Future<Position?> lastKnown() async {
    if (_cached != null && DateTime.now().difference(_at!) < const Duration(minutes: 10)) {
      return _cached;
    }
    try {
      final perm = await Geolocator.checkPermission();
      if (perm != LocationPermission.always && perm != LocationPermission.whileInUse) return null;
      final pos =
          await Geolocator.getLastKnownPosition() ??
          await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 6)),
          );
      _cached = pos;
      _at = DateTime.now();
      return pos;
    } catch (_) {
      return null;
    }
  }

  /// Distance in km to [p], or null when either position is unknown.
  /// Beyond this, the user is out of town and travel times only confuse.
  static const nearbyKm = 60.0;

  /// Distance in km to [p] when the user is in the same city; null when
  /// either position is unknown or the user is out of town.
  static double? kmTo(PlanLocation? p, Position? me) {
    if (p == null || me == null) return null;
    final km = TravelEstimate.distanceKm(me.latitude, me.longitude, p.lat, p.lng);
    return km <= nearbyKm ? km : null;
  }
}
