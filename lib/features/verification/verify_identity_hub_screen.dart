import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:nyto_app/app/session.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/kyc/kyc_session.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';
import 'package:nyto_app/features/settings/settings_chrome.dart';
import 'package:nyto_app/features/verification/digilocker_step.dart';
import 'package:nyto_app/features/verification/selfie_step.dart';
import 'package:nyto_app/features/verification/verification_success_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Opens the verification gate. Returns `true` only when the server says the
/// user is APPROVED. Local KYC prefs are a cache, used only when offline.
Future<bool> openVerificationGate(
  BuildContext context, {
  required String reason,
}) async {
  final before = await NytoSession.currentUser();
  if (before?.isServerVerified == true) {
    await KycSession.markServerApproved();
    return true;
  }

  if (!context.mounted) return false;

  final result = await Navigator.of(context).push<bool>(
    onboardingRoute(VerifyIdentityHubScreen(reason: reason, gateMode: true)),
  );
  if (result == true) return true;

  final after = await NytoSession.currentUser();
  if (after != null) {
    if (after.isServerVerified) await KycSession.markServerApproved();
    return after.isServerVerified;
  }
  // Offline: trust the cache; the server re-checks when booking.
  return KycSession.isVerified();
}

// ═══════════════════════════════════════════════════════════════════════════
// Documents
// ═══════════════════════════════════════════════════════════════════════════

/// The ID the guest chose. `apiType` matches the backend `IdDocumentType`.
class _Doc {
  const _Doc(
    this.apiType,
    this.label,
    this.short,
    this.side,
    this.icon,
    this.aspect,
  );

  final String apiType;
  final String label;

  /// How the title refers to it: "Photo of your …".
  final String short;
  final String side;
  final IconData icon;

  /// Width / height of the physical document, for the capture frame.
  final double aspect;
}

const _docs = [
  _Doc(
    'AADHAAR',
    'Aadhaar card',
    'Aadhaar',
    'Front side, with your photo',
    Icons.badge_outlined,
    1.586,
  ),
  _Doc(
    'PAN',
    'PAN card',
    'PAN card',
    'Front side',
    Icons.credit_card_rounded,
    1.586,
  ),
  _Doc(
    'DRIVING_LICENCE',
    'Driving licence',
    'driving licence',
    'Front side, with your photo',
    Icons.directions_car_outlined,
    1.586,
  ),
  _Doc(
    'PASSPORT',
    'Passport',
    'passport',
    'The page with your photo',
    Icons.menu_book_outlined,
    1.42,
  ),
];

_Doc? _docFor(String? apiType) {
  for (final d in _docs) {
    if (d.apiType == apiType) return d;
  }
  return null;
}

/// Which document was submitted last — shown on the hub and reused if the
/// selfie step has to re-create the ID record. Local only.
abstract final class _DocPrefs {
  static const _key = 'nyto_kyc_doc_type';

  static Future<String?> load() async =>
      (await SharedPreferences.getInstance()).getString(_key);

  static Future<void> save(String apiType) async =>
      (await SharedPreferences.getInstance()).setString(_key, apiType);

  static Future<void> clear() async =>
      (await SharedPreferences.getInstance()).remove(_key);
}

/// A new ID record on the server needs a fresh selfie attached to it, so
/// submitting an ID resets the local selfie flag.
Future<void> _markIdSubmitted(String apiType) async {
  await KycSession.clear();
  await KycSession.markDigilockerLinked();
  await _DocPrefs.save(apiType);
}

Widget _reveal(BuildContext context, int index, Widget child) {
  if (MediaQuery.disableAnimationsOf(context)) return child;
  return NytoReveal(index: index, child: child);
}

// ═══════════════════════════════════════════════════════════════════════════
// Hub
// ═══════════════════════════════════════════════════════════════════════════

enum _Stage { notStarted, inProgress, inReview, approved, rejected }

/// Verification hub: ID document → live selfie → review. Opened from Profile
/// and as the booking gate.
class VerifyIdentityHubScreen extends StatefulWidget {
  const VerifyIdentityHubScreen({
    super.key,
    this.reason =
        'Everyone at a NYTO table or meetup is verified. It takes about two minutes, once.',
    this.gateMode = false,
  });

  final String reason;
  final bool gateMode;

  @override
  State<VerifyIdentityHubScreen> createState() =>
      _VerifyIdentityHubScreenState();
}

class _VerifyIdentityHubScreenState extends State<VerifyIdentityHubScreen> {
  bool _loading = true;
  bool _working = false;

  /// Server `verificationStatus`; null when we couldn't reach the server.
  String? _server;
  bool _idDone = false;
  bool _selfieDone = false;
  String? _docType;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final user = await NytoSession.currentUser();
    final server = user?.verificationStatus.toUpperCase();
    if (server == 'APPROVED') await KycSession.markServerApproved();
    final id = await KycSession.isDigilockerLinked();
    final selfie = await KycSession.isSelfieDone();
    final doc = await _DocPrefs.load();
    if (!mounted) return;
    setState(() {
      _server = server;
      _idDone = id;
      _selfieDone = selfie;
      _docType = doc;
      _loading = false;
    });
  }

  _Stage get _stage {
    if (_server == 'APPROVED') return _Stage.approved;
    if (_server == 'REJECTED') return _Stage.rejected;
    if (_idDone && _selfieDone) {
      return _Stage.inReview;
    }
    if (_idDone || _selfieDone || _server == 'SUBMITTED') {
      return _Stage.inProgress;
    }
    return _Stage.notStarted;
  }

  Future<void> _runId() async {
    final ok = await Navigator.of(
      context,
    ).push<bool>(onboardingRoute(_DocumentChoiceScreen(initial: _docType)));
    await _refresh();
    if (!mounted || ok != true) return;
    if (!_selfieDone) await _runSelfie();
  }

  Future<void> _runSelfie() async {
    await Navigator.of(context).push(
      onboardingRoute(
        SelfieStep(
          data: OnboardingData(),
          standalone: true,
          documentType: _docType,
          onContinue: () => Navigator.of(context).pop(),
        ),
      ),
    );
    await _refresh();
    if (!mounted) return;
    if (_idDone && _selfieDone) await _finish();
  }

  Future<void> _finish() async {
    final approved = _server == 'APPROVED';
    await Navigator.of(
      context,
    ).push(onboardingRoute(VerificationSuccessScreen(inReview: !approved)));
    if (!mounted) return;
    if (widget.gateMode) {
      Navigator.of(context).pop(approved);
    } else {
      await _refresh();
    }
  }

  Future<void> _startOver() async {
    setState(() => _working = true);
    await KycSession.clear();
    await _DocPrefs.clear();
    if (!mounted) return;
    setState(() => _working = false);
    await _runId();
  }

  Future<void> _primary() async {
    switch (_stage) {
      case _Stage.approved:
      case _Stage.inReview:
        Navigator.of(context).pop(_stage == _Stage.approved);
      case _Stage.rejected:
        await _startOver();
      case _Stage.notStarted:
      case _Stage.inProgress:
        if (!_idDone) {
          await _runId();
        } else if (!_selfieDone) {
          await _runSelfie();
        }
    }
  }

  String get _primaryLabel => switch (_stage) {
    _Stage.approved => widget.gateMode ? 'Continue' : 'Done',
    _Stage.inReview => 'Done',
    _Stage.rejected => 'Start again',
    _ => !_idDone ? 'Add your ID' : 'Take your selfie',
  };

  @override
  Widget build(BuildContext context) {
    final stage = _stage;
    final body = _loading
        ? const _HubSkeleton()
        : RefreshIndicator(
            color: NytoColors.cta,
            backgroundColor: NytoColors.surfaceElevated,
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                0,
                NytoSpace.xs,
                0,
                NytoSpace.xl,
              ),
              children: [
                _reveal(
                  context,
                  0,
                  _StatusHeader(stage: stage, reason: widget.reason),
                ),
                if (_server == null) ...[
                  const SizedBox(height: NytoSpace.md),
                  NytoErrorBanner(
                    title: 'Couldn’t check your status',
                    message:
                        'We couldn’t reach NYTO, so this shows what’s saved on this phone.',
                    onRetry: _refresh,
                  ),
                ],
                const SizedBox(height: NytoSpace.xl),
                if (stage != _Stage.approved) ...[
                  _reveal(
                    context,
                    1,
                    _StepTile(
                      number: 1,
                      title: 'ID document',
                      subtitle: _idDone
                          ? '${_docFor(_docType)?.label ?? 'Document'} added'
                          : 'Aadhaar, PAN, driving licence or passport',
                      done: _idDone && stage != _Stage.rejected,
                      enabled: stage != _Stage.rejected,
                      onTap: _runId,
                    ),
                  ),
                  const SizedBox(height: NytoSpace.sm),
                  _reveal(
                    context,
                    2,
                    _StepTile(
                      number: 2,
                      title: 'Live selfie',
                      subtitle: _selfieDone
                          ? 'Selfie added'
                          : _idDone
                          ? 'A quick photo we match to your ID'
                          : 'Add your ID first',
                      done: _selfieDone && stage != _Stage.rejected,
                      enabled: _idDone && stage != _Stage.rejected,
                      onTap: _runSelfie,
                    ),
                  ),
                  const SizedBox(height: NytoSpace.section),
                ],
                _reveal(context, 3, const _WhyWeAsk()),
              ],
            ),
          );

    final footer = NytoButton(
      label: _primaryLabel,
      loading: _working,
      onPressed: _loading ? null : _primary,
    );

    if (widget.gateMode) {
      return OnboardingScaffold(
        step: 1,
        totalSteps: 1,
        showProgress: false,
        footer: footer,
        child: body,
      );
    }

    return SettingsPageScaffold(
      title: 'Verification',
      footer: footer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: NytoSpace.gutter),
        child: body,
      ),
    );
  }
}

class _StatusHeader extends StatelessWidget {
  const _StatusHeader({required this.stage, required this.reason});

  final _Stage stage;
  final String reason;

  @override
  Widget build(BuildContext context) {
    final (String title, String body, NytoTag tag) = switch (stage) {
      _Stage.approved => (
        'You’re verified',
        'You’re cleared to book tables and join meetups. Nothing more to do.',
        const NytoTag(
          'Verified',
          tone: NytoTagTone.accent,
          icon: Icons.verified_rounded,
        ),
      ),
      _Stage.inReview => (
        'We’re checking your details',
        'A NYTO teammate is matching your selfie to your ID. Your status updates here once it’s done.',
        const NytoTag(
          'In review',
          tone: NytoTagTone.neutral,
          icon: Icons.hourglass_top_rounded,
        ),
      ),
      _Stage.rejected => (
        'We couldn’t verify you',
        'Your last submission wasn’t approved — usually a blurry photo or a mismatch. Start again with a clear ID photo and a fresh selfie.',
        const NytoTag(
          'Not approved',
          tone: NytoTagTone.danger,
          icon: Icons.error_outline_rounded,
        ),
      ),
      _Stage.inProgress => (
        'Almost there',
        'Finish the remaining step to send your details for review.',
        const NytoTag(
          'In progress',
          tone: NytoTagTone.outline,
          icon: Icons.timelapse_rounded,
        ),
      ),
      _Stage.notStarted => (
        'Verify your identity',
        reason,
        const NytoTag(
          'Not verified',
          tone: NytoTagTone.outline,
          icon: Icons.shield_outlined,
        ),
      ),
    };

    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          tag,
          const SizedBox(height: NytoSpace.md),
          Semantics(header: true, child: Text(title, style: NytoText.title1)),
          const SizedBox(height: NytoSpace.xs),
          Text(body, style: NytoText.callout.copyWith(fontSize: 15)),
        ],
      ),
    );
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({
    required this.number,
    required this.title,
    required this.subtitle,
    required this.done,
    required this.enabled,
    required this.onTap,
  });

  final int number;
  final String title;
  final String subtitle;
  final bool done;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: enabled,
      enabled: enabled,
      label: 'Step $number, $title. ${done ? 'Done. ' : ''}$subtitle',
      excludeSemantics: true,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: enabled ? 1 : 0.55,
        child: NytoCard(
          onTap: enabled ? onTap : null,
          padding: const EdgeInsets.fromLTRB(
            NytoSpace.md,
            14,
            NytoSpace.sm,
            14,
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done ? NytoColors.cta : NytoColors.surfaceSoft,
                ),
                child: done
                    ? const Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 22,
                      )
                    : Text('$number', style: NytoText.bodyStrong),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: NytoText.headline.copyWith(fontSize: 16),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: NytoText.footnote.copyWith(
                        color: done ? NytoColors.cta : NytoColors.subtext,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                enabled
                    ? (done
                          ? Icons.refresh_rounded
                          : Icons.chevron_right_rounded)
                    : Icons.lock_outline_rounded,
                size: done ? 20 : 22,
                color: NytoColors.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WhyWeAsk extends StatelessWidget {
  const _WhyWeAsk();

  @override
  Widget build(BuildContext context) {
    const items = [
      (
        Icons.groups_outlined,
        'Everyone is who they say they are',
        'Every guest at a table or meetup has been through the same check.',
      ),
      (
        Icons.lock_outline_rounded,
        'Your documents stay private',
        'Only the NYTO review team sees them. They’re never shown on your profile or to other guests.',
      ),
      (
        Icons.timer_outlined,
        'About two minutes, once',
        'A photo of your ID, then a selfie. A teammate reviews it and your status updates here.',
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const NytoSectionHeader(title: 'Why we ask'),
        const SizedBox(height: NytoSpace.md),
        for (final (icon, title, body) in items)
          Padding(
            padding: const EdgeInsets.only(bottom: NytoSpace.md),
            child: MergeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  NytoIconTile(icon: icon, size: 36, accent: true),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: NytoText.bodyStrong),
                        const SizedBox(height: 2),
                        Text(body, style: NytoText.callout),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _HubSkeleton extends StatelessWidget {
  const _HubSkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Checking your verification status',
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(height: NytoSpace.xs),
          NytoSkeleton(width: 110, height: 26, radius: NytoRadius.pill),
          SizedBox(height: NytoSpace.md),
          NytoSkeleton(width: 240, height: 32),
          SizedBox(height: NytoSpace.xs),
          NytoSkeleton(height: 14),
          SizedBox(height: 6),
          NytoSkeleton(width: 200, height: 14),
          SizedBox(height: NytoSpace.xl),
          NytoSkeleton(height: 72, radius: NytoRadius.card),
          SizedBox(height: NytoSpace.sm),
          NytoSkeleton(height: 72, radius: NytoRadius.card),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Step 1a — choose a document
// ═══════════════════════════════════════════════════════════════════════════

/// Pops `true` once an ID has been submitted.
class _DocumentChoiceScreen extends StatefulWidget {
  const _DocumentChoiceScreen({this.initial});

  final String? initial;

  @override
  State<_DocumentChoiceScreen> createState() => _DocumentChoiceScreenState();
}

class _DocumentChoiceScreenState extends State<_DocumentChoiceScreen> {
  static const _digilocker = 'DIGILOCKER';
  late String? _choice = _docFor(widget.initial)?.apiType;

  Future<void> _continue() async {
    final choice = _choice;
    if (choice == null) return;
    final nav = Navigator.of(context);
    if (choice == _digilocker) {
      final data = OnboardingData();
      await nav.push(
        onboardingRoute(
          DigilockerStep(
            data: data,
            standalone: true,
            onContinue: () => nav.pop(),
          ),
        ),
      );
      if (!mounted) return;
      if (data.digilockerLinked) {
        await _DocPrefs.save('AADHAAR');
        if (mounted) nav.pop(true);
      } else {
        // DigiLocker isn't available — fall back to an Aadhaar photo.
        setState(() => _choice = 'AADHAAR');
      }
      return;
    }
    final doc = _docFor(choice)!;
    final ok = await nav.push<bool>(
      onboardingRoute(_DocumentCaptureScreen(doc: doc)),
    );
    if (ok == true && mounted) nav.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      step: 1,
      totalSteps: 2,
      showProgress: false,
      footer: NytoButton(
        label: 'Continue',
        onPressed: _choice == null ? null : _continue,
      ),
      child: ListView(
        padding: const EdgeInsets.only(bottom: NytoSpace.xl),
        children: [
          const NytoScreenTitle(
            eyebrow: 'Step 1 of 2',
            title: 'Choose your ID',
            subtitle:
                'Any one of these works. It needs your name and photo on it.',
          ),
          const SizedBox(height: NytoSpace.xl),
          for (var i = 0; i < _docs.length; i++) ...[
            _reveal(
              context,
              i,
              _ChoiceTile(
                icon: _docs[i].icon,
                title: _docs[i].label,
                subtitle: _docs[i].side,
                selected: _choice == _docs[i].apiType,
                onTap: () => setState(() => _choice = _docs[i].apiType),
              ),
            ),
            const SizedBox(height: NytoSpace.sm),
          ],
          const SizedBox(height: NytoSpace.sm),
          Row(
            children: [
              const Expanded(child: NytoDivider()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: NytoSpace.sm),
                child: Text('or', style: NytoText.caption),
              ),
              const Expanded(child: NytoDivider()),
            ],
          ),
          const SizedBox(height: NytoSpace.md),
          _reveal(
            context,
            _docs.length,
            _ChoiceTile(
              icon: Icons.cloud_done_outlined,
              title: 'DigiLocker',
              subtitle: 'Coming soon · share Aadhaar without a photo',
              selected: _choice == _digilocker,
              onTap: () => setState(() => _choice = _digilocker),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: '$title. $subtitle',
      excludeSemantics: true,
      child: NytoCard(
        onTap: onTap,
        selected: selected,
        padding: const EdgeInsets.fromLTRB(14, 14, NytoSpace.md, 14),
        child: Row(
          children: [
            NytoIconTile(icon: icon, size: 42, accent: selected),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: NytoText.headline.copyWith(
                      fontSize: 16,
                      color: selected
                          ? NytoColors.ctaDeep
                          : NytoColors.headline,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(subtitle, style: NytoText.footnote),
                ],
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? NytoColors.cta : Colors.transparent,
                border: Border.all(
                  color: selected ? NytoColors.cta : NytoColors.borderStrong,
                  width: 1.5,
                ),
              ),
              child: selected
                  ? const Icon(
                      Icons.check_rounded,
                      size: 14,
                      color: Colors.white,
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Step 1b — photo of the document
// ═══════════════════════════════════════════════════════════════════════════

/// Pops `true` once the ID is submitted.
class _DocumentCaptureScreen extends StatefulWidget {
  const _DocumentCaptureScreen({required this.doc});

  final _Doc doc;

  @override
  State<_DocumentCaptureScreen> createState() => _DocumentCaptureScreenState();
}

class _DocumentCaptureScreenState extends State<_DocumentCaptureScreen> {
  final _picker = ImagePicker();
  XFile? _photo;
  bool _picking = false;
  bool _submitting = false;
  String? _error;

  Future<void> _pick(ImageSource source) async {
    if (_picking) return;
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 2000,
        imageQuality: 85,
      );
      if (!mounted) return;
      setState(() => _photo = file ?? _photo);
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.code.contains('access_denied')
            ? (source == ImageSource.camera
                  ? 'Camera access is off for NYTO. Turn it on in Settings, or choose a photo from your gallery.'
                  : 'Photo access is off for NYTO. Turn it on in Settings, or take a photo instead.')
            : (e.message ??
                  'We couldn’t open the ${source == ImageSource.camera ? 'camera' : 'gallery'}.');
      });
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _submit() async {
    if (_photo == null || _submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      // The backend stores a document reference; file upload is not wired yet.
      await verificationApi.submitId(documentType: widget.doc.apiType);
      await _markIdSubmitted(widget.doc.apiType);
      if (!mounted) return;
      HapticFeedback.lightImpact();
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'We couldn’t reach NYTO. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final doc = widget.doc;
    final photo = _photo;

    return OnboardingScaffold(
      step: 1,
      totalSteps: 2,
      showProgress: false,
      footer: photo == null
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NytoButton(
                  label: 'Take a photo',
                  icon: Icons.photo_camera_outlined,
                  loading: _picking,
                  onPressed: () => _pick(ImageSource.camera),
                ),
                const SizedBox(height: NytoSpace.xs),
                NytoButton.secondary(
                  label: 'Choose from gallery',
                  onPressed: _picking ? null : () => _pick(ImageSource.gallery),
                ),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NytoButton(
                  label: 'Use this photo',
                  loading: _submitting,
                  onPressed: _submit,
                ),
                const SizedBox(height: NytoSpace.xs),
                NytoButton.secondary(
                  label: 'Retake',
                  onPressed: _submitting
                      ? null
                      : () => _pick(ImageSource.camera),
                ),
              ],
            ),
      child: ListView(
        padding: const EdgeInsets.only(bottom: NytoSpace.xl),
        children: [
          NytoScreenTitle(
            eyebrow: 'Step 1 of 2',
            title: 'Photo of your ${doc.short}',
            subtitle: doc.side,
          ),
          const SizedBox(height: NytoSpace.xl),
          AspectRatio(
            aspectRatio: doc.aspect,
            child: AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              child: photo == null
                  ? _EmptyFrame(key: const ValueKey('empty'), icon: doc.icon)
                  : ClipRRect(
                      key: ValueKey(photo.path),
                      borderRadius: BorderRadius.circular(NytoRadius.card),
                      child: Semantics(
                        image: true,
                        label: 'Photo of your ${doc.label}',
                        child: Image.file(
                          File(photo.path),
                          fit: BoxFit.cover,
                          width: double.infinity,
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: NytoSpace.lg),
          if (_error != null) ...[
            NytoErrorBanner(
              message: _error!,
              onDismiss: () => setState(() => _error = null),
            ),
            const SizedBox(height: NytoSpace.lg),
          ],
          Text(
            photo == null ? 'For a clear photo' : 'Before you send it',
            style: NytoText.label,
          ),
          const SizedBox(height: NytoSpace.sm),
          for (final tip
              in photo == null
                  ? const [
                      'Lay it flat on a plain, dark surface',
                      'All four corners in the frame',
                      'No glare over your photo or name',
                    ]
                  : const [
                      'Your name and photo are sharp',
                      'Nothing is cut off or covered',
                    ])
            Padding(
              padding: const EdgeInsets.only(bottom: NytoSpace.xs),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: NytoColors.cta,
                  ),
                  const SizedBox(width: NytoSpace.xs),
                  Expanded(child: Text(tip, style: NytoText.callout)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _EmptyFrame extends StatelessWidget {
  const _EmptyFrame({super.key, required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: _DashedFramePainter(),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: NytoColors.surfaceElevated,
          borderRadius: BorderRadius.circular(NytoRadius.card),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 36, color: NytoColors.muted),
            const SizedBox(height: NytoSpace.xs),
            Text('No photo yet', style: NytoText.footnote),
          ],
        ),
      ),
    );
  }
}

class _DashedFramePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(NytoRadius.card),
    );
    final path = Path()..addRRect(rrect.deflate(0.75));
    final paint = Paint()
      ..color = NytoColors.borderStrong
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 8), paint);
        d += 14;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
