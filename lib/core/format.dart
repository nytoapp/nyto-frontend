/// Display formatting shared across screens.
abstract final class NytoFormat {
  /// ₹1,299 · ₹12,450 · ₹1,23,450 (Indian digit grouping).
  static String inr(num amount) {
    final negative = amount < 0;
    final whole = amount.abs().round().toString();
    String grouped;
    if (whole.length <= 3) {
      grouped = whole;
    } else {
      final last3 = whole.substring(whole.length - 3);
      var rest = whole.substring(0, whole.length - 3);
      final parts = <String>[];
      while (rest.length > 2) {
        parts.insert(0, rest.substring(rest.length - 2));
        rest = rest.substring(0, rest.length - 2);
      }
      if (rest.isNotEmpty) parts.insert(0, rest);
      grouped = '${parts.join(',')},$last3';
    }
    return '${negative ? '-' : ''}₹$grouped';
  }

  /// "8:00 pm" → "8:00 PM".
  static String time(String raw) =>
      raw.replaceAll(RegExp(r'\s*am\b'), '\u00A0AM').replaceAll(RegExp(r'\s*pm\b'), '\u00A0PM');

  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  static String weekdayShort(DateTime d) => _weekdays[d.weekday - 1];
  static String monthShort(DateTime d) => _months[d.month - 1];

  /// "Sat, 5 Dec"
  static String dayDate(DateTime d) => '${weekdayShort(d)}, ${d.day} ${monthShort(d)}';

  /// "SkyGarden Madhapur" + "Madhapur" → "SkyGarden Madhapur" (no repeat);
  /// otherwise "Venue · Area".
  static String venueArea(String venue, String? area) {
    final a = area?.trim() ?? '';
    if (a.isEmpty || venue.toLowerCase().contains(a.toLowerCase())) {
      return venue;
    }
    return venue.isEmpty ? a : '$venue · $a';
  }
}
