import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/theme/ds_tokens.dart';
import 'package:nyto_app/features/chats/data/chats_models.dart' show GroupKind, GroupRef;

String _str(Object? v, [String fallback = '']) => v is String ? v : (v == null ? fallback : '$v');
int _int(Object? v, [int fallback = 0]) => v is int ? v : (v is num ? v.toInt() : int.tryParse('$v') ?? fallback);
DateTime _time(Object? v) => (v is String ? DateTime.tryParse(v)?.toLocal() : null) ?? DateTime.now();
Map<String, dynamic> _map(Object? v) => v is Map ? v.cast<String, dynamic>() : const {};
List<Map<String, dynamic>> _list(Object? v) => v is List ? v.whereType<Map>().map((m) => m.cast<String, dynamic>()).toList() : const [];

enum PassSource { table, meetup }

enum PassStatus {
  confirmed,
  attended,
  noShow,
  cancelled;

  static PassStatus parse(Object? v) => switch (_str(v)) {
    'ATTENDED' => attended,
    'NO_SHOW' => noShow,
    'CANCELLED' => cancelled,
    _ => confirmed,
  };
}

enum CancelTier {
  full,
  half,
  locked;

  static CancelTier parse(Object? v) => switch (_str(v)) {
    'FULL' => full,
    'HALF' => half,
    _ => locked,
  };
}

/// The exact terms the server will apply if the guest cancels now.
@immutable
class CancelTerms {
  const CancelTerms({
    required this.tier,
    required this.refundPct,
    required this.refundAmount,
    required this.fullRefundUntil,
    required this.cancelClosesAt,
  });

  final CancelTier tier;
  final int refundPct;
  final int refundAmount;
  final DateTime fullRefundUntil;
  final DateTime cancelClosesAt;

  bool get allowed => tier != CancelTier.locked;

  static CancelTerms? fromJson(Object? raw) {
    final j = _map(raw);
    if (j.isEmpty) return null;
    return CancelTerms(
      tier: CancelTier.parse(j['tier']),
      refundPct: _int(j['refundPct']),
      refundAmount: _int(j['refundAmount']),
      fullRefundUntil: _time(j['fullRefundUntil']),
      cancelClosesAt: _time(j['cancelClosesAt']),
    );
  }
}

@immutable
class Pass {
  const Pass({
    required this.id,
    required this.source,
    required this.planId,
    required this.title,
    required this.category,
    required this.coverImageUrl,
    required this.place,
    required this.startsAt,
    required this.status,
    required this.code,
    required this.seats,
    required this.lockedSeats,
    required this.paid,
    required this.refundAmount,
    required this.refundDone,
    required this.checkedIn,
    required this.cancel,
    this.ticketSent = false,
  });

  final String id;
  final PassSource source;
  final String planId;
  final String title;
  final DsCategory category;
  final String? coverImageUrl;
  final String place;
  final DateTime startsAt;
  final PassStatus status;
  final String? code;
  final int seats;
  final int lockedSeats;
  final int paid;
  final int? refundAmount;
  final bool refundDone;
  final bool checkedIn;
  final CancelTerms? cancel;

  /// The host has sent a ticket for this plan (a movie seat, say).
  final bool ticketSent;

  /// The plan's group chat, for "Open chat".
  GroupRef get chat => GroupRef(source == PassSource.table ? GroupKind.table : GroupKind.meetup, planId);

  bool get isFree => paid == 0;

  factory Pass.fromJson(Map<String, dynamic> j) {
    final refund = _map(j['refund']);
    final code = _str(j['code']);
    return Pass(
      id: _str(j['id']),
      source: _str(j['source']) == 'meetup' ? PassSource.meetup : PassSource.table,
      planId: _str(j['planId']),
      title: _str(j['title'], 'Your plan'),
      category: DsCategory.parse(_str(j['category'])),
      coverImageUrl: j['coverImageUrl'] as String?,
      place: _str(j['place']),
      startsAt: _time(j['startsAt']),
      status: PassStatus.parse(j['status']),
      code: code.isEmpty ? null : code,
      seats: _int(j['seats'], 1),
      lockedSeats: _int(j['lockedSeats']),
      paid: _int(j['paid']),
      refundAmount: refund.isEmpty ? null : _int(refund['amount']),
      refundDone: refund['done'] == true,
      checkedIn: j['checkedIn'] == true,
      cancel: CancelTerms.fromJson(j['cancel']),
      ticketSent: j['ticketSent'] == true,
    );
  }

  /// "2 spots · private table", "1 spot".
  String get spotsLine {
    final spots = seats == 1 ? '1 spot' : '$seats spots';
    return lockedSeats > 0 ? '$spots · private group' : spots;
  }
}

/// Where a hosted plan is in time, decided by the server.
enum HostedPhase { upcoming, live, ended }

@immutable
class HostedPlan {
  const HostedPlan({
    this.phase = HostedPhase.upcoming,
    required this.planId,
    required this.title,
    required this.category,
    required this.coverImageUrl,
    required this.startsAt,
    required this.sold,
    required this.capacity,
  });

  final String planId;
  final String title;
  final DsCategory category;
  final String? coverImageUrl;
  final DateTime startsAt;
  final int sold;
  final int capacity;
  final HostedPhase phase;

  factory HostedPlan.fromJson(Map<String, dynamic> j) => HostedPlan(
    planId: _str(j['planId']),
    title: _str(j['title'], 'Your plan'),
    category: DsCategory.parse(_str(j['category'])),
    coverImageUrl: j['coverImageUrl'] as String?,
    startsAt: _time(j['startsAt']),
    sold: _int(j['sold']),
    capacity: _int(j['capacity']),
    phase: switch (j['phase']) {
      'LIVE' => HostedPhase.live,
      'ENDED' => HostedPhase.ended,
      _ => HostedPhase.upcoming,
    },
  );
}

@immutable
class PassBook {
  const PassBook({required this.upcoming, required this.past, required this.hosted});
  final List<Pass> upcoming;
  final List<Pass> past;
  final List<HostedPlan> hosted;

  factory PassBook.fromJson(Map<String, dynamic> j) => PassBook(
    upcoming: _list(j['upcoming']).map(Pass.fromJson).toList(),
    past: _list(j['past']).map(Pass.fromJson).toList(),
    hosted: _list(j['hosted']).map(HostedPlan.fromJson).toList(),
  );
}

@immutable
class ProfileStats {
  const ProfileStats({required this.outingsAttended, required this.streak, required this.reliabilityPct, required this.reliabilityNeeds});

  final int outingsAttended;
  final int streak;

  /// Null until [reliabilityNeeds] more plans are finished.
  final int? reliabilityPct;
  final int reliabilityNeeds;

  factory ProfileStats.fromJson(Map<String, dynamic> j) => ProfileStats(
    outingsAttended: _int(j['outingsAttended']),
    streak: _int(j['streak']),
    reliabilityPct: j['reliabilityPct'] is num ? _int(j['reliabilityPct']) : null,
    reliabilityNeeds: _int(j['reliabilityNeeds']),
  );
}

/// One stamp in the plan passport: a plan the member showed up for.
@immutable
class PassportStamp {
  const PassportStamp({
    required this.id,
    required this.title,
    required this.category,
    required this.startsAt,
    this.area,
    this.coverImageUrl,
  });

  final String id;
  final String title;

  /// dining | sports | movies | games | music | work
  final String category;
  final DateTime startsAt;
  final String? area;
  final String? coverImageUrl;

  factory PassportStamp.fromJson(Map<String, dynamic> j) => PassportStamp(
    id: j['id'] as String? ?? '',
    title: j['title'] as String? ?? 'A NYTO plan',
    category: j['category'] as String? ?? 'dining',
    startsAt: _time(j['startsAt']),
    area: j['area'] as String?,
    coverImageUrl: j['coverImageUrl'] as String?,
  );
}

/// The member's plan passport. People met come as a count and initials only.
@immutable
class PlanPassport {
  const PlanPassport({required this.stamps, required this.areas, required this.peopleMet, required this.metInitials});

  static const empty = PlanPassport(stamps: [], areas: [], peopleMet: 0, metInitials: []);

  final List<PassportStamp> stamps;
  final List<String> areas;
  final int peopleMet;
  final List<String> metInitials;

  factory PlanPassport.fromJson(Map<String, dynamic> j) {
    List<Object?> list(Object? v) => v is List ? v : const [];
    return PlanPassport(
      stamps: [
        for (final s in list(j['stamps']))
          if (s is Map) PassportStamp.fromJson(s.cast<String, dynamic>()),
      ].where((s) => s.id.isNotEmpty).toList(growable: false),
      areas: [
        for (final a in list(j['areas']))
          if (a is String && a.trim().isNotEmpty) a,
      ],
      peopleMet: _int(j['peopleMet']),
      metInitials: [
        for (final i in list(j['metInitials']))
          if (i is String && i.isNotEmpty) i.substring(0, 1),
      ],
    );
  }
}

/// Data access for Passes and profile stats.
class PassesRepository {
  const PassesRepository(this._api);
  final ApiClient _api;
  static const _timeout = Duration(seconds: 12);

  Future<PassBook> load() async => PassBook.fromJson(await _api.get('/passes', auth: true).timeout(_timeout));

  /// The ticket the host sent me for a plan.
  Future<Uint8List> ticket(String planId) async {
    final json = await _api.get('/meetups/${Uri.encodeComponent(planId)}/ticket', auth: true).timeout(const Duration(seconds: 20));
    return base64Decode(json['data'] as String);
  }

  Future<PlanPassport> passport() async {
    final json = await _api.get('/passes/passport', auth: true).timeout(_timeout);
    return PlanPassport.fromJson(_map(json['passport']));
  }

  Future<ProfileStats> stats() async {
    final json = await _api.get('/passes/stats', auth: true).timeout(_timeout);
    return ProfileStats.fromJson(_map(json['stats']));
  }

  /// Cancels under the terms the server shows; the response is not needed.
  Future<void> cancel(Pass pass) {
    final path = pass.source == PassSource.table
        ? '/bookings/${Uri.encodeComponent(pass.id)}/cancel'
        : '/meetups/registrations/${Uri.encodeComponent(pass.id)}/cancel';
    return _api.post(path, auth: true).timeout(_timeout);
  }
}

final passesRepository = PassesRepository(apiClient);
