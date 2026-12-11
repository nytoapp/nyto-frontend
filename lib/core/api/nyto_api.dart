import 'package:nyto_app/core/api/api_client.dart';

/// Profile endpoints for the signed-in user.
///
/// Sign-in and session handling live in `AuthRepository` — this class never
/// issues or stores tokens.
class AuthApi {
  AuthApi(this._api);

  final ApiClient _api;

  Future<Map<String, dynamic>> me() => _api.get('/auth/me', auth: true);

  Future<Map<String, dynamic>> updateMe(Map<String, dynamic> body) {
    return _api.patch('/auth/me', auth: true, body: body);
  }

  Future<Map<String, dynamic>> deleteMe() {
    return _api.delete('/auth/me', auth: true);
  }
}

class TablesApi {
  TablesApi(this._api);

  final ApiClient _api;

  Future<Map<String, dynamic>> listRaw({
    String filter = 'this_week',
    String? city,
    String? area,
    int? priceMin,
    int? priceMax,
    String? day,
    String? tableType,
    String? paymentType,
  }) {
    final query = <String, String>{'filter': filter};
    final trimmedCity = city?.trim();
    if (trimmedCity != null && trimmedCity.isNotEmpty) {
      query['city'] = trimmedCity;
    }
    final trimmedArea = area?.trim();
    if (trimmedArea != null && trimmedArea.isNotEmpty) {
      query['area'] = trimmedArea;
    }
    if (priceMin != null) query['priceMin'] = '$priceMin';
    if (priceMax != null) query['priceMax'] = '$priceMax';
    if (day != null && day.isNotEmpty) query['day'] = day;
    if (tableType != null && tableType.isNotEmpty) {
      query['tableType'] = tableType;
    }
    if (paymentType != null && paymentType.isNotEmpty) {
      query['paymentType'] = paymentType;
    }
    return _api.get('/tables', query: query, auth: true);
  }

  Future<List<Map<String, dynamic>>> list({
    String filter = 'this_week',
    String? city,
    String? area,
    int? priceMin,
    int? priceMax,
    String? day,
    String? tableType,
    String? paymentType,
  }) async {
    final json = await listRaw(
      filter: filter,
      city: city,
      area: area,
      priceMin: priceMin,
      priceMax: priceMax,
      day: day,
      tableType: tableType,
      paymentType: paymentType,
    );
    final tables = json['tables'];
    if (tables is! List) return [];
    return tables.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> getById(String id) {
    return _api.get('/tables/$id');
  }
}

class LocationsApi {
  LocationsApi(this._api);

  final ApiClient _api;

  Future<Map<String, dynamic>> launch() => _api.get('/locations/launch');

  Future<Map<String, dynamic>> nearestArea({
    required double lat,
    required double lng,
  }) {
    return _api.post(
      '/locations/nearest-area',
      body: {'lat': lat, 'lng': lng},
    );
  }
}

class BookingsApi {
  BookingsApi(this._api);

  final ApiClient _api;

  Future<Map<String, dynamic>> create({
    required String tableId,
    required String bookingType,
    required int seatsBooked,
    bool lockRemaining = false,
  }) {
    return _api.post(
      '/bookings',
      auth: true,
      body: {
        'tableId': tableId,
        'bookingType': bookingType,
        'seatsBooked': seatsBooked,
        if (lockRemaining) 'lockRemaining': true,
      },
    );
  }

  Future<Map<String, dynamic>> paymentConfig() {
    return _api.get('/bookings/payment-config', auth: true);
  }

  Future<Map<String, dynamic>> createRazorpayOrder(String bookingId) {
    return _api.post('/bookings/$bookingId/razorpay/order', auth: true);
  }

  Future<Map<String, dynamic>> confirmRazorpay({
    required String bookingId,
    required String orderId,
    required String paymentId,
    required String signature,
  }) {
    return _api.post(
      '/bookings/$bookingId/razorpay/confirm',
      auth: true,
      body: {
        'razorpay_order_id': orderId,
        'razorpay_payment_id': paymentId,
        'razorpay_signature': signature,
      },
    );
  }

  /// Dev stub pay — only works when backend Razorpay keys are empty.
  Future<Map<String, dynamic>> pay({
    required String bookingId,
    required String method,
  }) {
    return _api.post(
      '/bookings/$bookingId/pay',
      auth: true,
      body: {'method': method},
    );
  }

  Future<List<Map<String, dynamic>>> listMine() async {
    final json = await _api.get('/bookings/me', auth: true);
    final bookings = json['bookings'];
    if (bookings is! List) return [];
    return bookings.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> get(String bookingId) {
    return _api.get('/bookings/$bookingId', auth: true);
  }

  Future<Map<String, dynamic>> reveal(String bookingId) {
    return _api.get('/bookings/$bookingId/reveal', auth: true);
  }

  Future<Map<String, dynamic>> cancel(String bookingId) {
    return _api.post('/bookings/$bookingId/cancel', auth: true);
  }
}

class SupportApi {
  SupportApi(this._api);

  final ApiClient _api;

  Future<Map<String, dynamic>> createTicket({
    required String subject,
    required String category,
    required String message,
    String? bookingId,
    String? venueId,
  }) {
    return _api.post(
      '/support',
      auth: true,
      body: {
        'subject': subject,
        'category': category,
        'message': message,
        if (bookingId != null) 'bookingId': bookingId,
        if (venueId != null) 'venueId': venueId,
      },
    );
  }

  Future<List<Map<String, dynamic>>> listMine() async {
    final json = await _api.get('/support/me', auth: true);
    final tickets = json['tickets'];
    if (tickets is! List) return [];
    return tickets.cast<Map<String, dynamic>>();
  }
}

class VerificationApi {
  VerificationApi(this._api);

  final ApiClient _api;

  Future<Map<String, dynamic>> submitId({
    required String documentType,
    String documentUrl = 'local://id-upload',
  }) {
    return _api.post(
      '/verification/id',
      auth: true,
      body: {'documentType': documentType, 'documentUrl': documentUrl},
    );
  }

  Future<Map<String, dynamic>> submitSelfie({
    String selfieUrl = 'local://selfie-capture',
  }) {
    return _api.post(
      '/verification/selfie',
      auth: true,
      body: {'selfieUrl': selfieUrl},
    );
  }
}

class MeetupsApi {
  MeetupsApi(this._api);

  final ApiClient _api;

  Future<List<Map<String, dynamic>>> listGroups() async {
    final json = await _api.get('/meetups/groups', auth: true);
    final groups = json['groups'];
    if (groups is! List) return [];
    return groups.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> getGroup(String id) {
    return _api.get('/meetups/groups/$id', auth: true);
  }

  Future<Map<String, dynamic>> joinGroup(String id) {
    return _api.post('/meetups/groups/$id/membership', auth: true);
  }

  Future<Map<String, dynamic>> leaveGroup(String id) {
    return _api.delete('/meetups/groups/$id/membership', auth: true);
  }

  Future<List<Map<String, dynamic>>> list({String? kind, String? groupId}) async {
    final query = <String, String>{};
    if (kind != null && kind.isNotEmpty) query['kind'] = kind;
    if (groupId != null && groupId.isNotEmpty) query['groupId'] = groupId;
    final json = await _api.get('/meetups', query: query, auth: true);
    final meetups = json['meetups'];
    if (meetups is! List) return [];
    return meetups.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> get(String id) {
    return _api.get('/meetups/$id', auth: true);
  }

  /// Holds [seats] spots (the guest plus friends) on a meetup.
  Future<Map<String, dynamic>> register(String meetupId, {int seats = 1}) {
    return _api.post('/meetups/$meetupId/registrations', auth: true, body: {'seats': seats});
  }

  Future<List<Map<String, dynamic>>> listMyRegistrations() async {
    final json = await _api.get('/meetups/registrations/me', auth: true);
    final rows = json['registrations'];
    if (rows is! List) return [];
    return rows.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> createRazorpayOrder(String registrationId) {
    return _api.post(
      '/meetups/registrations/$registrationId/razorpay/order',
      auth: true,
    );
  }

  Future<Map<String, dynamic>> confirmRazorpay({
    required String registrationId,
    required String orderId,
    required String paymentId,
    required String signature,
  }) {
    return _api.post(
      '/meetups/registrations/$registrationId/razorpay/confirm',
      auth: true,
      body: {
        'razorpay_order_id': orderId,
        'razorpay_payment_id': paymentId,
        'razorpay_signature': signature,
      },
    );
  }

  Future<Map<String, dynamic>> stubPay({
    required String registrationId,
    required String method,
  }) {
    return _api.post(
      '/meetups/registrations/$registrationId/pay',
      auth: true,
      body: {'method': method},
    );
  }

  Future<Map<String, dynamic>> cancel(String registrationId) {
    return _api.post(
      '/meetups/registrations/$registrationId/cancel',
      auth: true,
    );
  }

  Future<List<Map<String, dynamic>>> messages(String meetupId) async {
    final json = await _api.get('/meetups/$meetupId/messages', auth: true);
    final rows = json['messages'];
    if (rows is! List) return [];
    return rows.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> sendMessage({
    required String meetupId,
    required String body,
    String? clientMessageId,
  }) {
    return _api.post(
      '/meetups/$meetupId/messages',
      auth: true,
      body: {
        'body': body,
        if (clientMessageId != null) 'clientMessageId': clientMessageId,
      },
    );
  }
}

final authApi = AuthApi(apiClient);
final tablesApi = TablesApi(apiClient);
final locationsApi = LocationsApi(apiClient);
final bookingsApi = BookingsApi(apiClient);
final verificationApi = VerificationApi(apiClient);
final supportApi = SupportApi(apiClient);
final meetupsApi = MeetupsApi(apiClient);
