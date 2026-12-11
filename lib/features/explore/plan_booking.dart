import 'package:flutter/material.dart';
import 'package:nyto_app/features/checkout/party_size_screen.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';

/// Entry point for booking an Explore plan, whichever inventory it lives in
/// (supper tables or meetups). Completes when the guest leaves the flow,
/// booked or not, so callers can refresh what they show.
abstract final class PlanBooking {
  static Future<void> start(BuildContext context, PlanCard plan) => PartySizeScreen.open(context, plan);
}
