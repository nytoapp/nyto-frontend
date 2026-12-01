import 'package:nyto_app/domain/table.dart';

/// Client-side Home lanes until backend visibility windows ship.
/// No fabricated "invitations" — only real open / instant / coming-up lists.
class HomeLanes {
  const HomeLanes({
    this.open = const [],
    this.instant = const [],
    this.comingUp = const [],
  });

  final List<UpcomingTable> open;
  final List<UpcomingTable> instant;
  final List<UpcomingTable> comingUp;

  bool get isEmpty => open.isEmpty && instant.isEmpty && comingUp.isEmpty;

  static HomeLanes from(List<UpcomingTable> tables, {DateTime? now}) {
    if (tables.isEmpty) return const HomeLanes();
    final n = now ?? DateTime.now();
    final sorted = [...tables]..sort((a, b) {
        final aT = a.startsAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bT = b.startsAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return aT.compareTo(bT);
      });

    final instant = <UpcomingTable>[];
    final regular = <UpcomingTable>[];

    for (final t in sorted) {
      final start = t.startsAt;
      if (start != null && start.isBefore(n)) continue;
      if (t.isInstant && t.bookable && t.seatsLeft > 0) {
        instant.add(t);
      } else {
        regular.add(t);
      }
    }

    final open = <UpcomingTable>[];
    final coming = <UpcomingTable>[];

    for (final t in regular) {
      final start = t.startsAt;
      if (start == null) {
        open.add(t);
        continue;
      }
      final hours = start.difference(n).inHours;
      if (hours <= 120) {
        open.add(t);
      } else {
        coming.add(t);
      }
    }

    return HomeLanes(open: open, instant: instant, comingUp: coming);
  }
}
