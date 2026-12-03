import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/kyc/kyc_session.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

/// Live selfie capture. Submits the selfie step to the backend, which
/// attaches it to the latest ID submission.
class SelfieStep extends StatefulWidget {
  const SelfieStep({
    super.key,
    required this.data,
    required this.onContinue,
    this.standalone = false,
    this.documentType,
  });

  final OnboardingData data;
  final VoidCallback onContinue;
  final bool standalone;

  /// The ID chosen in step 1 (backend `IdDocumentType`). Used only if the
  /// server has no ID on file and the record has to be re-created.
  final String? documentType;

  @override
  State<SelfieStep> createState() => _SelfieStepState();
}

class _SelfieStepState extends State<SelfieStep> with WidgetsBindingObserver {
  CameraController? _controller;
  bool _initializing = true;
  String? _cameraError;
  String? _submitError;
  bool _captured = false;
  bool _capturing = false;
  bool _submitting = false;
  bool _isFront = true;
  bool _initInFlight = false;
  XFile? _photo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  /// The camera plugin must release the device when the app goes to the
  /// background, and re-open it on return — otherwise the preview freezes.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _controller;
    if (state == AppLifecycleState.inactive) {
      if (c == null || !c.value.isInitialized) return;
      _controller = null;
      c.dispose();
      if (mounted) setState(() => _initializing = !_captured);
    } else if (state == AppLifecycleState.resumed && _controller == null) {
      if (!_captured) _initCamera();
    }
  }

  Future<void> _initCamera() async {
    // The permission dialog fires inactive → resumed; don't open twice.
    if (_initInFlight) return;
    _initInFlight = true;
    if (!_initializing || _cameraError != null) {
      setState(() {
        _initializing = true;
        _cameraError = null;
      });
    }
    try {
      final cameras = await availableCameras();
      final front = cameras.where(
        (c) => c.lensDirection == CameraLensDirection.front,
      );
      final cam = front.isNotEmpty
          ? front.first
          : (cameras.isEmpty ? null : cameras.first);
      if (cam == null) {
        if (!mounted) return;
        setState(() {
          _initializing = false;
          _cameraError = 'We couldn’t find a camera on this phone.';
        });
        return;
      }
      final controller = CameraController(
        cam,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _isFront = cam.lensDirection == CameraLensDirection.front;
        _initializing = false;
      });
    } on CameraException catch (e) {
      if (!mounted) return;
      final denied =
          e.code.contains('AccessDenied') || e.code.contains('Restricted');
      setState(() {
        _initializing = false;
        _cameraError = denied
            ? 'Camera access is off for NYTO. Turn it on in your phone’s Settings, then try again.'
            : 'The camera didn’t start. ${e.description ?? 'Try again.'}';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _cameraError =
            'The camera didn’t start. Close other camera apps and try again.';
      });
    } finally {
      _initInFlight = false;
    }
  }

  Future<void> _capture() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized || _capturing) return;
    setState(() => _capturing = true);
    try {
      final file = await c.takePicture();
      try {
        await c.pausePreview();
      } catch (_) {}
      if (!mounted) return;
      HapticFeedback.selectionClick();
      setState(() {
        _photo = file;
        _captured = true;
        _capturing = false;
        _submitError = null;
        widget.data.selfieCaptured = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _capturing = false;
        _submitError = 'That photo didn’t take. Hold still and try again.';
      });
    }
  }

  Future<Map<String, dynamic>> _submitSelfie() async {
    try {
      return await verificationApi.submitSelfie();
    } on ApiException catch (e) {
      // No ID on file (e.g. a fresh install): re-create it with the document
      // the guest chose in step 1, then attach the selfie.
      final type = widget.documentType;
      if (e.statusCode == 400 && type != null) {
        await verificationApi.submitId(documentType: type);
        return verificationApi.submitSelfie();
      }
      rethrow;
    }
  }

  Future<void> _finish() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    try {
      final res = await _submitSelfie();
      final verification = res['verification'];
      final status = verification is Map
          ? verification['status']?.toString()
          : null;
      await KycSession.markSelfieDone();
      if (res['autoApproved'] == true || status?.toUpperCase() == 'APPROVED') {
        await KycSession.markServerApproved();
      }
      if (!mounted) return;
      widget.onContinue();
    } on ApiException catch (e) {
      if (mounted) setState(() => _submitError = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _submitError =
              'We couldn’t reach NYTO, so your selfie wasn’t sent. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _retake() async {
    final c = _controller;
    setState(() {
      _captured = false;
      _photo = null;
      _submitError = null;
      widget.data.selfieCaptured = false;
    });
    if (c != null && c.value.isInitialized) {
      try {
        await c.resumePreview();
      } catch (_) {}
    } else {
      await _initCamera();
    }
  }

  /// Debug builds only: lets emulators without a camera get past this step.
  void _debugSkipCamera() {
    setState(() {
      _captured = true;
      _photo = null;
      _cameraError = null;
      widget.data.selfieCaptured = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ready = _controller?.value.isInitialized == true;

    final footer = _captured
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NytoButton(
                label: 'Use this selfie',
                loading: _submitting,
                onPressed: _finish,
              ),
              const SizedBox(height: NytoSpace.xs),
              NytoButton.secondary(
                label: 'Retake',
                onPressed: _submitting ? null : _retake,
              ),
            ],
          )
        : NytoButton(
            label: 'Take selfie',
            icon: Icons.photo_camera_outlined,
            loading: _capturing,
            onPressed: ready ? _capture : null,
          );

    return OnboardingScaffold(
      step: 2,
      totalSteps: 2,
      showProgress: false,
      footer: footer,
      child: ListView(
        padding: const EdgeInsets.only(bottom: NytoSpace.xl),
        children: [
          NytoScreenTitle(
            eyebrow: widget.standalone ? 'Step 2 of 2' : null,
            title: _captured ? 'Looking good?' : 'Take a live selfie',
            subtitle: _captured
                ? 'Make sure your whole face is clear and well lit.'
                : 'We match it to your ID. It’s never shown on your profile.',
          ),
          const SizedBox(height: NytoSpace.xl),
          AspectRatio(
            aspectRatio: 3 / 4,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(NytoRadius.hero),
              child: ColoredBox(
                color: Colors.black,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (_photo != null)
                      Semantics(
                        image: true,
                        label: 'Your selfie',
                        child: Transform.flip(
                          flipX: _isFront,
                          child: Image.file(
                            File(_photo!.path),
                            fit: BoxFit.cover,
                            width: double.infinity,
                            height: double.infinity,
                          ),
                        ),
                      )
                    else if (_captured)
                      const _PreviewMessage(
                        icon: Icons.bug_report_outlined,
                        text: 'Debug build: camera skipped.',
                      )
                    else if (ready)
                      Semantics(
                        label: 'Camera preview',
                        child: FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox(
                            width:
                                _controller!.value.previewSize?.height ?? 480,
                            height:
                                _controller!.value.previewSize?.width ?? 640,
                            child: CameraPreview(_controller!),
                          ),
                        ),
                      )
                    else if (_initializing)
                      const Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                      )
                    else
                      _PreviewMessage(
                        icon: Icons.no_photography_outlined,
                        text: _cameraError ?? 'The camera isn’t ready yet.',
                        action: NytoButton(
                          label: 'Try again',
                          variant: NytoButtonVariant.onDark,
                          size: NytoButtonSize.small,
                          expand: false,
                          onPressed: _initCamera,
                        ),
                        secondary: kDebugMode
                            ? TextButton(
                                onPressed: _debugSkipCamera,
                                child: Text(
                                  'Skip camera (debug build)',
                                  style: NytoText.footnote.copyWith(
                                    color: Colors.white,
                                  ),
                                ),
                              )
                            : null,
                      ),
                    if (ready && !_captured)
                      const IgnorePointer(
                        child: CustomPaint(painter: _FaceGuidePainter()),
                      ),
                    if (ready && !_captured)
                      Positioned(
                        top: NytoSpace.md,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: _OnPreviewPill(
                            icon: Icons.face_retouching_natural_outlined,
                            text: 'Fit your face inside the oval',
                          ),
                        ),
                      ),
                    if (_photo != null)
                      Positioned(
                        left: NytoSpace.md,
                        right: NytoSpace.md,
                        bottom: NytoSpace.md,
                        child: Center(
                          child: _OnPreviewPill(
                            icon: Icons.check_circle_rounded,
                            text: 'Captured',
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: NytoSpace.lg),
          if (_submitError != null) ...[
            NytoErrorBanner(
              title: _captured ? 'Selfie not sent' : null,
              message: _submitError!,
              onDismiss: () => setState(() => _submitError = null),
            ),
            const SizedBox(height: NytoSpace.lg),
          ],
          if (!_captured)
            const Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                NytoTag(
                  'Good light',
                  tone: NytoTagTone.outline,
                  icon: Icons.wb_sunny_outlined,
                ),
                NytoTag(
                  'Face the camera',
                  tone: NytoTagTone.outline,
                  icon: Icons.center_focus_strong_outlined,
                ),
                NytoTag(
                  'No sunglasses or cap',
                  tone: NytoTagTone.outline,
                  icon: Icons.visibility_outlined,
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Error / status text on the black preview — always white.
class _PreviewMessage extends StatelessWidget {
  const _PreviewMessage({
    required this.icon,
    required this.text,
    this.action,
    this.secondary,
  });

  final IconData icon;
  final String text;
  final Widget? action;
  final Widget? secondary;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(NytoSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 32, color: Colors.white),
            const SizedBox(height: NytoSpace.sm),
            Semantics(
              liveRegion: true,
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: NytoText.callout.copyWith(color: Colors.white),
              ),
            ),
            if (action != null) ...[
              const SizedBox(height: NytoSpace.lg),
              action!,
            ],
            if (secondary != null) ...[
              const SizedBox(height: NytoSpace.xxs),
              secondary!,
            ],
          ],
        ),
      ),
    );
  }
}

class _OnPreviewPill extends StatelessWidget {
  const _OnPreviewPill({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: NytoSpace.xs,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(NytoRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: Colors.white),
          const SizedBox(width: 6),
          Text(text, style: NytoText.label.copyWith(color: Colors.white)),
        ],
      ),
    );
  }
}

class _FaceGuidePainter extends CustomPainter {
  const _FaceGuidePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final oval = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.45),
      width: size.width * 0.62,
      height: size.height * 0.5,
    );
    final overlay = Paint()..color = Colors.black.withValues(alpha: 0.4);
    final clear = Path()
      ..addRect(Offset.zero & size)
      ..addOval(oval)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(clear, overlay);

    final ring = Paint()
      ..color = Colors.white.withValues(alpha: 0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawOval(oval, ring);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
