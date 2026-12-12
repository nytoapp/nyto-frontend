/// What checkout promises about cancelling, from the plan's start time.
///
/// Mirrors the server's policy (nyto-backend src/lib/cancellationPolicy.ts):
/// more than 24h before → 100% refund, 3–24h → 50%, under 3h → no cancelling.
/// Free plans never involve a refund, so they only talk about freeing the spot.
library;

const int fullRefundHours = 24;
const int noCancelHours = 3;

String cancelPromise({required DateTime startsAt, required bool isFree, DateTime? now}) {
  final left = startsAt.difference(now ?? DateTime.now());
  if (left < const Duration(hours: noCancelHours)) {
    return 'Starts within $noCancelHours hours: this pass can’t be cancelled.';
  }
  if (isFree) return 'Plans change? Cancel up to $noCancelHours hours before to free your spot.';
  if (left > const Duration(hours: fullRefundHours)) {
    return 'Full refund if you cancel more than $fullRefundHours hours before.';
  }
  return 'Starts within $fullRefundHours hours: cancelling refunds 50% until $noCancelHours hours before.';
}
