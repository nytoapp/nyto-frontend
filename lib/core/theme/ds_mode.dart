import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How the member picked their look.
enum DsAppearance { light, dark, system }

/// The app-wide light / dark choice.
///
/// One switch for the whole app: the opening screen's sun/moon button and
/// Settings → Appearance both write here, and every `DsColors` surface reads
/// from it. Until the member picks, NYTO matches the phone, and keeps
/// matching it when the phone changes.
abstract final class DsMode {
  static const _key = 'nyto.theme.dark';

  static final DsModeNotifier dark = DsModeNotifier(_system());

  static DsAppearance _appearance = DsAppearance.system;

  static bool get isDark => dark.value;

  static DsAppearance get appearance => _appearance;

  static bool _system() => PlatformDispatcher.instance.platformBrightness == Brightness.dark;

  /// Reads the saved choice. Call once before `runApp`.
  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // The opening screen kept its own switch before it became app-wide.
      final saved = prefs.getBool(_key) ?? prefs.getBool('nyto.opening.dark');
      if (saved != null) {
        _appearance = saved ? DsAppearance.dark : DsAppearance.light;
        dark.value = saved;
      }
    } catch (_) {
      // Storage unavailable: keep following the phone.
    }
  }

  static Future<void> set(bool value) => choose(value ? DsAppearance.dark : DsAppearance.light);

  static Future<void> toggle() => set(!dark.value);

  static Future<void> choose(DsAppearance next) async {
    _appearance = next;
    final value = switch (next) {
      DsAppearance.light => false,
      DsAppearance.dark => true,
      DsAppearance.system => _system(),
    };
    final changed = dark.value != value;
    dark.value = value;
    // Rebuild listeners even when only the choice (not the colours) moved.
    if (!changed) dark.ping();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('nyto.opening.dark');
      if (next == DsAppearance.system) {
        await prefs.remove(_key);
      } else {
        await prefs.setBool(_key, value);
      }
    } catch (_) {
      // The choice still applies for this session.
    }
  }

  /// The phone switched light / dark: follow it when the member hasn't picked.
  static void syncSystem() {
    if (_appearance == DsAppearance.system) dark.value = _system();
  }
}

/// A bool notifier that can also announce a change of choice with the same value.
class DsModeNotifier extends ValueNotifier<bool> {
  DsModeNotifier(super.value);

  void ping() => notifyListeners();
}
