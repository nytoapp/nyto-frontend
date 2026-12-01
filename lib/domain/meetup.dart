class MeetupPricing {
  const MeetupPricing({
    required this.seatSubtotal,
    required this.gst,
    required this.total,
  });

  final int seatSubtotal;
  final int gst;
  final int total;

  factory MeetupPricing.fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return const MeetupPricing(seatSubtotal: 0, gst: 0, total: 0);
    }
    return MeetupPricing(
      seatSubtotal: json['seatSubtotal'] as int? ?? 0,
      gst: json['gst'] as int? ?? 0,
      total: json['total'] as int? ?? 0,
    );
  }
}

class MeetupGroupSummary {
  const MeetupGroupSummary({
    required this.id,
    required this.name,
    required this.slug,
    this.description,
    this.interests = const [],
    this.city = 'Hyderabad',
    this.memberCount = 0,
    this.meetupCount = 0,
    this.joined = false,
  });

  final String id;
  final String name;
  final String slug;
  final String? description;
  final List<String> interests;
  final String city;
  final int memberCount;
  final int meetupCount;
  final bool joined;

  factory MeetupGroupSummary.fromJson(Map<String, dynamic> json) {
    final interestsRaw = json['interests'];
    return MeetupGroupSummary(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      slug: json['slug'] as String? ?? '',
      description: json['description'] as String?,
      interests: interestsRaw is List
          ? interestsRaw.whereType<String>().toList()
          : const [],
      city: json['city'] as String? ?? 'Hyderabad',
      memberCount: json['memberCount'] as int? ?? 0,
      meetupCount: json['meetupCount'] as int? ?? 0,
      joined: json['joined'] as bool? ?? false,
    );
  }
}

class MeetupRegistration {
  const MeetupRegistration({
    required this.id,
    required this.meetupId,
    required this.status,
    this.seats = 1,
    this.amountPaid,
    this.checkInCode,
    this.paidAt,
    this.checkedInAt,
  });

  final String id;
  final String meetupId;
  final String status;
  final int seats;
  final int? amountPaid;
  final String? checkInCode;
  final DateTime? paidAt;
  final DateTime? checkedInAt;

  bool get isConfirmed =>
      status == 'CONFIRMED' || status == 'ATTENDED';

  factory MeetupRegistration.fromJson(Map<String, dynamic> json) {
    return MeetupRegistration(
      id: json['id'] as String,
      meetupId: json['meetupId'] as String? ?? '',
      status: json['status'] as String? ?? '',
      seats: json['seats'] as int? ?? 1,
      amountPaid: json['amountPaid'] as int?,
      checkInCode: json['checkInCode'] as String?,
      paidAt: DateTime.tryParse(json['paidAt'] as String? ?? ''),
      checkedInAt: DateTime.tryParse(json['checkedInAt'] as String? ?? ''),
    );
  }
}

class Meetup {
  const Meetup({
    required this.id,
    required this.groupId,
    required this.kind,
    required this.status,
    required this.title,
    required this.startsAt,
    required this.capacity,
    required this.publicLocation,
    required this.ticketAmount,
    this.description,
    this.category,
    this.endsAt,
    this.seatsTaken = 0,
    this.seatsLeft = 0,
    this.exactLocation,
    this.venueId,
    this.hostLabel,
    this.currency = 'INR',
    this.pricing = const MeetupPricing(seatSubtotal: 0, gst: 0, total: 0),
    this.groupName,
    this.venueName,
    this.myRegistration,
  });

  final String id;
  final String groupId;
  final String kind;
  final String status;
  final String title;
  final String? description;
  final String? category;
  final DateTime startsAt;
  final DateTime? endsAt;
  final int capacity;
  final int seatsTaken;
  final int seatsLeft;
  final String publicLocation;
  final String? exactLocation;
  final String? venueId;
  final String? hostLabel;
  final int ticketAmount;
  final String currency;
  final MeetupPricing pricing;
  final String? groupName;
  final String? venueName;
  final MeetupRegistration? myRegistration;

  bool get isFree => kind == 'FREE' || ticketAmount <= 0;
  bool get isFull => seatsLeft <= 0;
  bool get iAmIn => myRegistration?.isConfirmed == true;

  factory Meetup.fromJson(Map<String, dynamic> json) {
    final group = json['group'];
    final venue = json['venue'];
    final reg = json['myRegistration'];
    return Meetup(
      id: json['id'] as String,
      groupId: json['groupId'] as String? ?? '',
      kind: json['kind'] as String? ?? 'FREE',
      status: json['status'] as String? ?? 'PUBLISHED',
      title: json['title'] as String? ?? '',
      description: json['description'] as String?,
      category: json['category'] as String?,
      startsAt: DateTime.tryParse(json['startsAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      endsAt: DateTime.tryParse(json['endsAt'] as String? ?? ''),
      capacity: json['capacity'] as int? ?? 0,
      seatsTaken: json['seatsTaken'] as int? ?? 0,
      seatsLeft: json['seatsLeft'] as int? ?? 0,
      publicLocation: json['publicLocation'] as String? ?? '',
      exactLocation: json['exactLocation'] as String?,
      venueId: json['venueId'] as String?,
      hostLabel: json['hostLabel'] as String?,
      ticketAmount: json['ticketAmount'] as int? ?? 0,
      currency: json['currency'] as String? ?? 'INR',
      pricing: MeetupPricing.fromJson(
        json['pricing'] is Map<String, dynamic>
            ? json['pricing'] as Map<String, dynamic>
            : null,
      ),
      groupName: group is Map<String, dynamic>
          ? group['name'] as String?
          : null,
      venueName: venue is Map<String, dynamic>
          ? venue['name'] as String?
          : null,
      myRegistration: reg is Map<String, dynamic>
          ? MeetupRegistration.fromJson(reg)
          : null,
    );
  }
}

class MeetupRegistrationRow {
  const MeetupRegistrationRow({
    required this.registration,
    required this.meetup,
  });

  final MeetupRegistration registration;
  final Meetup meetup;

  factory MeetupRegistrationRow.fromJson(Map<String, dynamic> json) {
    final meetupJson = json['meetup'];
    final meetup = meetupJson is Map<String, dynamic>
        ? Meetup.fromJson({
            ...meetupJson,
            'myRegistration': {
              'id': json['id'],
              'meetupId': json['meetupId'],
              'status': json['status'],
              'seats': json['seats'],
              'amountPaid': json['amountPaid'],
              'checkInCode': json['checkInCode'],
              'paidAt': json['paidAt'],
              'checkedInAt': json['checkedInAt'],
            },
          })
        : Meetup.fromJson({
            'id': json['meetupId'] ?? '',
            'groupId': '',
            'kind': 'FREE',
            'status': 'PUBLISHED',
            'title': 'Meetup',
            'startsAt': DateTime.now().toIso8601String(),
            'capacity': 0,
            'publicLocation': '',
            'ticketAmount': 0,
          });
    return MeetupRegistrationRow(
      registration: MeetupRegistration.fromJson(json),
      meetup: meetup,
    );
  }
}
