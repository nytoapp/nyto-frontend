import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// First name shown on Profile. "Guest" is a signup placeholder, not a name.
class ProfileName {
  ProfileName._();

  static const _key = 'nyto_profile_first_name';

  static bool isPlaceholder(String? raw) {
    final name = raw?.trim() ?? '';
    return name.isEmpty || name.toLowerCase() == 'guest';
  }

  static String? real(String? raw) {
    final name = raw?.trim() ?? '';
    if (isPlaceholder(name)) return null;
    return tidy(name);
  }

  /// "sai" → "Sai", "mary ann" → "Mary Ann". Names typed with any capitals
  /// ("deVries", "McKay") are left exactly as the person wrote them.
  static String tidy(String name) {
    final words = name.trim().split(RegExp(r"\s+"));
    if (name != name.toLowerCase()) return words.join(" ");
    return words.map((w) => w.isEmpty ? w : w.characters.first.toUpperCase() + w.characters.skip(1).string).join(" ");
  }

  static Future<String?> loadLocal() async {
    final prefs = await SharedPreferences.getInstance();
    return real(prefs.getString(_key));
  }

  /// Forgets the name kept on this phone, so the next account starts clean.
  static Future<void> clearLocal() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }

  static Future<void> saveLocal(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, name.trim());
  }

  /// Writes the name locally first, then to the account, so Profile can show it
  /// even if the request is retried.
  static Future<String> save(String raw) async {
    final name = raw.trim();
    if (name.length < 2) {
      throw StateError('First name must be at least 2 letters');
    }
    await saveLocal(name);
    final json = await authApi.updateMe({'firstName': name});
    final user = json['user'];
    if (user is Map) {
      final saved = real(user['firstName'] as String?);
      if (saved != null) {
        await saveLocal(saved);
        return saved;
      }
    }
    return name;
  }
}
