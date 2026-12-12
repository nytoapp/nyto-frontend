import 'package:flutter/material.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/settings/settings_chrome.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Notification choices — a local preview. They're saved on this device the
/// moment they change; NYTO doesn't send push, email or SMS alerts yet, and
/// nothing here syncs to the server (master prompt Part 12).
class NotificationPreferencesScreen extends StatefulWidget {
  const NotificationPreferencesScreen({super.key});

  @override
  State<NotificationPreferencesScreen> createState() =>
      _NotificationPreferencesScreenState();
}

class _Pref {
  const _Pref(this.key, this.fallback);

  final String key;
  final bool fallback;
}

class _NotificationPreferencesScreenState
    extends State<NotificationPreferencesScreen> {
  static const _eventPush = _Pref('nyto_notif_event_push', true);
  static const _eventEmail = _Pref('nyto_notif_event_email', true);
  static const _eventSms = _Pref('nyto_notif_event_sms', false);
  static const _lastPush = _Pref('nyto_notif_last_push', false);
  static const _lastEmail = _Pref('nyto_notif_last_email', false);
  static const _lastSms = _Pref('nyto_notif_last_sms', false);
  static const _newsEmail = _Pref('nyto_notif_news_email', false);

  static const _all = [
    _eventPush,
    _eventEmail,
    _eventSms,
    _lastPush,
    _lastEmail,
    _lastSms,
    _newsEmail,
  ];

  int _tab = 0; // 0 event updates, 1 news
  SharedPreferences? _prefs;
  final Map<String, bool> _values = {};
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _prefs = prefs;
        _error = null;
        for (final p in _all) {
          _values[p.key] = prefs.getBool(p.key) ?? p.fallback;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Couldn’t read your saved choices.');
    }
  }

  bool _get(_Pref p) => _values[p.key] ?? p.fallback;

  Future<void> _set(_Pref p, bool v) async {
    setState(() => _values[p.key] = v);
    try {
      await _prefs?.setBool(p.key, v);
    } catch (_) {
      if (!mounted) return;
      setState(() => _values[p.key] = !v);
      showNytoToast(context, 'Couldn’t save that change.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SettingsPageScaffold(
      title: 'Notifications',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          NytoSpace.gutter,
          NytoSpace.xs,
          NytoSpace.gutter,
          NytoSpace.xxl,
        ),
        children: [
          const SettingsIntro(
            title: 'What should we tell you?',
            body: 'Pick how you’d like to hear from NYTO.',
          ),
          const SettingsNote(
            title: 'Saved on this device',
            text: 'NYTO doesn’t send alerts yet. When it does, it will use '
                'the choices you make here.',
          ),
          const SizedBox(height: NytoSpace.xl),
          NytoSegmented(
            segments: const [
              NytoSegment('Event updates'),
              NytoSegment('News & offers'),
            ],
            index: _tab,
            onChanged: (i) => setState(() => _tab = i),
          ),
          const SizedBox(height: NytoSpace.xl),
          if (_error != null)
            NytoErrorBanner(message: _error!, onRetry: _load)
          else if (_prefs == null)
            const _GroupSkeleton(rows: 3)
          else
            AnimatedSwitcher(
              duration: settingsMotion(
                context,
                const Duration(milliseconds: 180),
              ),
              child: _tab == 0 ? _buildEvents() : _buildNews(),
            ),
        ],
      ),
    );
  }

  Widget _channels(_Pref push, _Pref email, _Pref sms) {
    return SettingsGlassGroup(
      children: [
        SettingsToggleRow(
          icon: Icons.notifications_none_rounded,
          label: 'Push',
          value: _get(push),
          onChanged: (v) => _set(push, v),
        ),
        SettingsToggleRow(
          icon: Icons.mail_outline_rounded,
          label: 'Email',
          value: _get(email),
          onChanged: (v) => _set(email, v),
        ),
        SettingsToggleRow(
          icon: Icons.sms_outlined,
          label: 'SMS',
          value: _get(sms),
          onChanged: (v) => _set(sms, v),
        ),
      ],
    );
  }

  Widget _buildEvents() {
    return Column(
      key: const ValueKey('events'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _GroupHeader(
          title: 'Your booked plans',
          body: 'Venue details, your group chat opening and reminders.',
        ),
        _channels(_eventPush, _eventEmail, _eventSms),
        const SizedBox(height: NytoSpace.section),
        const _GroupHeader(
          title: 'Last-minute seats',
          body: 'When a spot opens up close to the start.',
        ),
        _channels(_lastPush, _lastEmail, _lastSms),
      ],
    );
  }

  Widget _buildNews() {
    return Column(
      key: const ValueKey('news'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _GroupHeader(
          title: 'News & offers',
          body: 'New venues, new areas and the odd offer. Never spam.',
        ),
        SettingsGlassGroup(
          children: [
            SettingsToggleRow(
              icon: Icons.mail_outline_rounded,
              label: 'Email',
              value: _get(_newsEmail),
              onChanged: (v) => _set(_newsEmail, v),
            ),
          ],
        ),
      ],
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        NytoSpace.xxs,
        0,
        NytoSpace.xxs,
        NytoSpace.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: NytoText.headline),
          ),
          const SizedBox(height: 2),
          Text(
            body,
            style: NytoText.footnote.copyWith(fontWeight: FontWeight.w400),
          ),
        ],
      ),
    );
  }
}

class _GroupSkeleton extends StatelessWidget {
  const _GroupSkeleton({required this.rows});

  final int rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < rows; i++) ...[
          const NytoSkeleton(height: 60, radius: NytoRadius.input),
          const SizedBox(height: NytoSpace.xs),
        ],
      ],
    );
  }
}
