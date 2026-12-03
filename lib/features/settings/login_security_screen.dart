import 'package:flutter/material.dart';
import 'package:nyto_app/app/session.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/auth/providers/facebook_auth.dart';
import 'package:nyto_app/core/auth/providers/google_auth.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/auth/welcome_screen.dart';
import 'package:nyto_app/features/settings/settings_chrome.dart';

const String _offlineMessage =
    'We couldn’t reach NYTO. Check your connection and try again.';

/// How you sign in (from `/auth/me`), log out, and delete the account.
class LoginSecurityScreen extends StatefulWidget {
  const LoginSecurityScreen({super.key});

  @override
  State<LoginSecurityScreen> createState() => _LoginSecurityScreenState();
}

class _LoginSecurityScreenState extends State<LoginSecurityScreen> {
  String? _email;
  String? _phone;
  String? _provider;
  Map<String, bool> _linked = const {};
  bool _loading = true;
  String? _loadError;
  bool _loggingOut = false;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String get _methodLabel => switch (_provider) {
        'GOOGLE' => 'Google',
        'APPLE' => 'Apple',
        'FACEBOOK' => 'Facebook',
        'EMAIL' => 'an email code',
        'PHONE' => 'a phone code',
        _ => 'NYTO',
      };

  String get _methodDetail => switch (_provider) {
        'GOOGLE' => 'You sign in with your Google account. No password.',
        'APPLE' => 'You sign in with your Apple ID. No password.',
        'FACEBOOK' => 'You sign in with your Facebook account. No password.',
        'EMAIL' => 'We send a one-time code to your email. No password.',
        'PHONE' => 'We send a one-time code to your phone. No password.',
        _ => 'NYTO never uses a password.',
      };

  IconData get _methodIcon => switch (_provider) {
        'GOOGLE' => Icons.g_mobiledata_rounded,
        'APPLE' => Icons.apple_rounded,
        'FACEBOOK' => Icons.facebook_rounded,
        'EMAIL' => Icons.mail_outline_rounded,
        'PHONE' => Icons.sms_outlined,
        _ => Icons.lock_outline_rounded,
      };

  String _formatPhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 12 && digits.startsWith('91')) {
      return '+91 ${digits.substring(2, 7)} ${digits.substring(7)}';
    }
    if (digits.length == 10) {
      return '+91 ${digits.substring(0, 5)} ${digits.substring(5)}';
    }
    return raw.startsWith('+') ? raw : '+$digits';
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final json = await authApi.me();
      final user = json['user'];
      if (!mounted) return;
      if (user is! Map) {
        setState(() {
          _loading = false;
          _loadError = 'NYTO sent back an empty account. Try again.';
        });
        return;
      }
      final linked = user['linkedProviders'];
      setState(() {
        _email = user['email'] as String?;
        _phone = user['phone'] as String?;
        _provider = (user['authProvider'] as String?)?.toUpperCase();
        _linked = linked is Map
            ? {
                for (final e in linked.entries)
                  if (e.value == true) '${e.key}': true,
              }
            : const {};
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = _offlineMessage;
      });
    }
  }

  Future<void> _signOutEverywhere() async {
    // Clear the provider sessions too, so the next sign-in re-prompts instead
    // of silently reusing whoever was signed in before.
    await NytoGoogleAuth.signOut();
    await NytoFacebookAuth.signOut();
    await NytoSession.signOut();
  }

  void _goToWelcome() {
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const WelcomeScreen()),
      (_) => false,
    );
  }

  Future<void> _logOut() async {
    if (_loggingOut || _deleting) return;
    setState(() => _loggingOut = true);
    try {
      await _signOutEverywhere();
    } catch (_) {
      if (!mounted) return;
      setState(() => _loggingOut = false);
      showNytoToast(context, 'Couldn’t log out. Try again.', error: true);
      return;
    }
    if (!mounted) return;
    _goToWelcome();
  }

  Future<void> _confirmDelete() async {
    if (_deleting || _loggingOut) return;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const _DeleteAccountDialog(),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _deleting = true);
    try {
      await authApi.deleteMe();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _deleting = false);
      showNytoToast(context, e.message, error: true);
      return;
    } catch (_) {
      if (!mounted) return;
      setState(() => _deleting = false);
      showNytoToast(context, _offlineMessage, error: true);
      return;
    }
    // The account is gone server-side; clearing local sessions is best effort.
    try {
      await _signOutEverywhere();
    } catch (_) {}
    if (!mounted) return;
    _goToWelcome();
  }

  @override
  Widget build(BuildContext context) {
    final email = (_email != null && _email!.trim().isNotEmpty)
        ? _email!.trim()
        : null;
    final phone = (_phone != null && _phone!.trim().isNotEmpty)
        ? _formatPhone(_phone!.trim())
        : null;
    final busy = _loggingOut || _deleting;

    return SettingsPageScaffold(
      title: 'Login & security',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          NytoSpace.gutter,
          NytoSpace.xs,
          NytoSpace.gutter,
          NytoSpace.xxl,
        ),
        children: [
          const SettingsIntro(
            title: 'How you sign in',
            body: 'No passwords at NYTO. Just your account or a one-time code.',
          ),
          if (_loading)
            const _MethodSkeleton()
          else if (_loadError != null)
            NytoErrorBanner(
              title: 'Couldn’t load your sign-in details',
              message: _loadError!,
              onRetry: _load,
            )
          else
            _MethodCard(
              icon: _methodIcon,
              title: 'Signed in with $_methodLabel',
              detail: _methodDetail,
              email: email,
              phone: phone,
              linked: _linked,
            ),
          const SizedBox(height: NytoSpace.section),
          const SettingsSectionLabel('Session'),
          SettingsGlassGroup(
            children: [
              SettingsNavRow(
                icon: Icons.logout_rounded,
                label: _loggingOut ? 'Logging out…' : 'Log out',
                subtitle: 'Sign out on this phone',
                showChevron: !_loggingOut,
                enabled: !busy || _loggingOut,
                trailing: _loggingOut ? const _RowSpinner() : null,
                onTap: _logOut,
              ),
            ],
          ),
          const SizedBox(height: NytoSpace.xl),
          const SettingsSectionLabel('Delete'),
          SettingsGlassGroup(
            children: [
              SettingsNavRow(
                icon: Icons.delete_outline_rounded,
                label: _deleting ? 'Deleting account…' : 'Delete account',
                subtitle: 'Permanently removes your NYTO account',
                destructive: true,
                showChevron: !_deleting,
                enabled: !busy || _deleting,
                trailing: _deleting
                    ? const _RowSpinner(color: NytoColors.danger)
                    : null,
                onTap: _confirmDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RowSpinner extends StatelessWidget {
  const _RowSpinner({this.color = NytoColors.cta});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 18,
      height: 18,
      child: CircularProgressIndicator(strokeWidth: 2, color: color),
    );
  }
}

class _MethodCard extends StatelessWidget {
  const _MethodCard({
    required this.icon,
    required this.title,
    required this.detail,
    required this.email,
    required this.phone,
    required this.linked,
  });

  final IconData icon;
  final String title;
  final String detail;
  final String? email;
  final String? phone;
  final Map<String, bool> linked;

  static const _names = {
    'google': 'Google',
    'apple': 'Apple',
    'facebook': 'Facebook',
    'email': 'Email',
    'phone': 'Phone',
  };

  @override
  Widget build(BuildContext context) {
    final methods = [
      for (final e in _names.entries)
        if (linked[e.key] == true) e.value,
    ];
    return NytoCard(
      padding: const EdgeInsets.all(NytoSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              NytoIconTile(icon: icon, size: 44, accent: true),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: NytoText.headline),
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      style: NytoText.footnote.copyWith(
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (email != null || phone != null) ...[
            const SizedBox(height: NytoSpace.md),
            const NytoDivider(),
            if (email != null) ...[
              const SizedBox(height: NytoSpace.md),
              NytoInfoRow(
                icon: Icons.alternate_email_rounded,
                label: 'Email',
                value: email!,
              ),
            ],
            if (phone != null) ...[
              const SizedBox(height: NytoSpace.md),
              NytoInfoRow(
                icon: Icons.phone_iphone_rounded,
                label: 'Phone',
                value: phone!,
              ),
            ],
          ],
          if (methods.length > 1) ...[
            const SizedBox(height: NytoSpace.md),
            const NytoDivider(),
            const SizedBox(height: NytoSpace.md),
            Text('Linked sign-in methods', style: NytoText.caption),
            const SizedBox(height: NytoSpace.xs),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final m in methods)
                  NytoTag(
                    m,
                    tone: NytoTagTone.accent,
                    icon: Icons.check_rounded,
                    dense: true,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MethodSkeleton extends StatelessWidget {
  const _MethodSkeleton();

  @override
  Widget build(BuildContext context) {
    return const NytoCard(
      padding: EdgeInsets.all(NytoSpace.lg),
      child: Row(
        children: [
          NytoSkeleton(width: 44, height: 44, radius: 14),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                NytoSkeleton(width: 170, height: 16),
                SizedBox(height: 8),
                NytoSkeleton(height: 12),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  static const _required = 'DELETE';
  final _controller = TextEditingController();

  bool get _matches => _controller.text.trim().toUpperCase() == _required;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
      actionsPadding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      title: Text('Delete your account?', style: NytoText.title3),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This permanently removes your NYTO account and can’t be '
              'undone. Type DELETE to confirm.',
              style: NytoText.callout,
            ),
            const SizedBox(height: NytoSpace.md),
            TextField(
              controller: _controller,
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.characters,
              style: NytoText.bodyStrong.copyWith(letterSpacing: 1.2),
              decoration: const InputDecoration(hintText: 'DELETE'),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) {
                if (_matches) Navigator.pop(context, true);
              },
            ),
          ],
        ),
      ),
      actions: [
        Row(
          children: [
            Expanded(
              child: NytoButton.secondary(
                label: 'Cancel',
                size: NytoButtonSize.medium,
                onPressed: () => Navigator.pop(context, false),
              ),
            ),
            const SizedBox(width: NytoSpace.sm),
            Expanded(
              child: NytoButton.destructive(
                label: 'Delete',
                size: NytoButtonSize.medium,
                onPressed:
                    _matches ? () => Navigator.pop(context, true) : null,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
