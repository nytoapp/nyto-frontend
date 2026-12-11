/// How long an unpaid meetup registration holds its seat (matches the API).
const meetupHoldDuration = Duration(minutes: 15);

/// When the seat hold for a freshly created registration expires.
///
/// Takes the earlier of the server's `holdExpiresInMs` and
/// `createdAt + meetupHoldDuration`, so the countdown never runs longer
/// than the server will honour.
DateTime? meetupHoldDeadline(
  Map<String, dynamic> response,
  Map<String, dynamic> registration, {
  DateTime? now,
}) {
  final t = now ?? DateTime.now();
  final ms = response['holdExpiresInMs'];
  final fromServer = ms is int ? t.add(Duration(milliseconds: ms)) : null;
  final created = DateTime.tryParse(registration['createdAt'] as String? ?? '');
  final fromCreated = created?.toLocal().add(meetupHoldDuration);
  if (fromCreated != null &&
      fromCreated.isAfter(t) &&
      (fromServer == null || fromCreated.isBefore(fromServer))) {
    return fromCreated;
  }
  return fromServer;
}
