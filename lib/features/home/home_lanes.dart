import 'package:nyto_app/domain/table.dart';

/// Splits the `/tables` list into the Home lanes.
///
/// - **Instant** — the backend's `instant` flag (weekend-today or the
///   underfill boost), bookable with seats left. A filtered view, not a type.
/// - **Open** — booking window is open (`bookable`), soonest first.
/// - **Coming up** — visible but locked until `bookingOpensAt`.
///
/// No fabricated rows: every list is a slice of what the API returned.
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
    final open = <UpcomingTable>[];
    final coming = <UpcomingTable>[];

    for (final t in sorted) {
      final start = t.startsAt;
      if (start != null && start.isBefore(n)) continue;

      if (t.isInstant && t.bookable && t.seatsLeft > 0) {
        instant.add(t);
      } else if (t.bookable) {
        open.add(t);
      } else {
        final opens = t.bookingOpensAt;
        // Locked until its window opens. A closed window with no future
        // opening (rare) still shows in Open, where it renders as closed.
        if (opens != null && opens.isAfter(n)) {
          coming.add(t);
        } else {
          open.add(t);
        }
      }
    }

    return HomeLanes(open: open, instant: instant, comingUp: coming);
  }
}

/// "Opens in 2d 4h" — the locked-table countdown copy.
String opensInLabel(DateTime? opensAt, [DateTime? now]) {
  final n = now ?? DateTime.now();
  if (opensAt == null) return 'Opens soon';
  if (!opensAt.isAfter(n)) return 'Open now';
  final d = opensAt.difference(n);
  if (d.inDays >= 1) {
    final hours = d.inHours % 24;
    return hours > 0 ? 'Opens in ${d.inDays}d ${hours}h' : 'Opens in ${d.inDays}d';
  }
  if (d.inHours >= 1) {
    final mins = d.inMinutes % 60;
    return mins > 0 ? 'Opens in ${d.inHours}h ${mins}m' : 'Opens in ${d.inHours}h';
  }
  final mins = d.inMinutes.clamp(1, 59);
  return 'Opens in ${mins}m';
}
