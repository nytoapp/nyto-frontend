import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:nyto_app/core/auth/auth_failure.dart';
import 'package:nyto_app/core/auth/auth_repository.dart';
import 'package:nyto_app/core/auth/auth_user.dart';
import 'package:nyto_app/core/auth/otp_autofill.dart';
import 'package:nyto_app/core/auth/phone_number.dart';
import 'package:nyto_app/core/auth/providers/apple_auth.dart';
import 'package:nyto_app/core/auth/providers/facebook_auth.dart';
import 'package:nyto_app/core/auth/providers/google_auth.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/widgets/auth/auth_flow_state.dart';

/// Obtains a credential from an external provider. Injected so tests can drive
/// success, cancellation and failure without touching platform channels.
typedef CredentialProvider = Future<String> Function();

/// Google additionally supports re-prompting for a different account.
typedef GoogleCredentialProvider =
    Future<String> Function({bool switchAccount});

/// All authentication behaviour for the auth step.
///
/// The UI reads [state] and calls intents; it never talks to a provider or the
/// API directly. Every async result is stamped with a generation so a late
/// callback from a cancelled or superseded attempt is discarded rather than
/// mutating state.
class AuthController extends ChangeNotifier {
  AuthController({
    AuthRepository? repository,
    GoogleCredentialProvider? googleCredential,
    CredentialProvider? appleCredential,
    CredentialProvider? facebookCredential,
    Future<String?> Function()? awaitSmsCode,
    Future<void> Function()? cancelSmsListener,
    Future<String?> Function()? phoneNumberHint,
    CountryDial? initialCountry,
    String initialPhone = '',
  }) : _repo = repository ?? authRepository,
       _googleCredential = googleCredential ?? NytoGoogleAuth.signIn,
       _appleCredential = appleCredential ?? NytoAppleAuth.signIn,
       _facebookCredential = facebookCredential ?? NytoFacebookAuth.signIn,
       _awaitSmsCode = awaitSmsCode ?? OtpAutofill.awaitCode,
       _cancelSmsListener = cancelSmsListener ?? OtpAutofill.cancel,
       _phoneNumberHint = phoneNumberHint ?? OtpAutofill.requestPhoneNumberHint,
       _country = initialCountry ?? OnboardingOptions.countries.first {
    _phoneRaw = initialPhone;
  }

  final AuthRepository _repo;
  final GoogleCredentialProvider _googleCredential;
  final CredentialProvider _appleCredential;
  final CredentialProvider _facebookCredential;
  final Future<String?> Function() _awaitSmsCode;
  final Future<void> Function() _cancelSmsListener;
  final Future<String?> Function() _phoneNumberHint;

  AuthFlowState _state = AuthFlowState.initial;
  AuthFlowState get state => _state;

  CountryDial _country;
  CountryDial get country => _country;

  String _phoneRaw = '';
  String get phoneRaw => _phoneRaw;

  String _code = '';
  String get code => _code;

  /// The server allows this many wrong tries per code.
  static const maxCodeAttempts = 5;

  AuthChannel _channel = AuthChannel.phone;

  /// Whether the code goes to a phone (SMS) or an inbox.
  AuthChannel get channel => _channel;

  String _email = '';
  String get email => _email;

  /// Wrong codes entered against the live challenge.
  int _failedAttempts = 0;
  int get failedAttempts => _failedAttempts;
  int get attemptsLeft =>
      (maxCodeAttempts - _failedAttempts).clamp(0, maxCodeAttempts);

  /// E.164 number the live OTP challenge was issued for.
  String? _challengePhone;

  /// Email address the live OTP challenge was issued for.
  String? _challengeEmail;

  AuthUser? _user;
  AuthUser? get user => _user;

  /// Bumped by every intent; async work compares against it before applying
  /// results, which is what makes late callbacks harmless.
  int _generation = 0;

  Timer? _countdown;
  bool _disposed = false;

  PhoneInput get phoneInput => PhoneNumbers.validate(_phoneRaw, _country);

  bool get canSubmitPhone => phoneInput.isValid && _state.canInteract;

  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$');

  bool get isEmailValid => _emailPattern.hasMatch(_email);

  bool get canSubmitEmail => isEmailValid && _state.canInteract;

  /// Send is allowed for whichever channel is active.
  bool get canSubmitContact =>
      _channel == AuthChannel.email ? canSubmitEmail : canSubmitPhone;

  /// Where the live code was sent, for the OTP screen.
  String get destinationLabel => _channel == AuthChannel.email
      ? (_challengeEmail ?? _email)
      : '${_country.dial} $_phoneRaw';

  bool get isCodeComplete => _code.length == 6;

  bool get canSubmitCode => isCodeComplete && _state.canInteract;

  String get phoneHint => PhoneNumbers.hint(_country);

  // ── Plumbing ────────────────────────────────────────────────────────────

  void _emit(AuthFlowState next) {
    if (_disposed) return;
    _state = next;
    notifyListeners();
  }

  bool _isCurrent(int generation) => !_disposed && generation == _generation;

  int _begin() => ++_generation;

  void _fail(int generation, Object error) {
    if (!_isCurrent(generation)) return;
    final failure = describeAuthError(error);
    _emit(
      _state.copyWith(
        busy: AuthBusy.none,
        clearHandoff: true,
        clearExchanging: true,
        // A cancellation is not an error: return to idle silently.
        error: failure.isCancellation ? null : failure.message,
        clearError: failure.isCancellation,
      ),
    );
  }

  // ── Navigation intents ──────────────────────────────────────────────────

  /// Opens the system phone-number sheet (Zomato-style). Does not change stage —
  /// the number field already lives on the choice screen.
  Future<void> requestPhoneNumberHint() => _offerPhoneNumberHint();

  /// Back from wherever we are. Deterministic and confined to the auth flow:
  /// OTP returns to the choice screen (where the phone field lives).
  /// Returns false when there is nowhere left to go, so the screen can pop.
  bool goBack() {
    if (_state.busy != AuthBusy.none) return true;

    switch (_state.stage) {
      case AuthStage.otpVerify:
        _begin();
        unawaited(_cancelSmsListener());
        _code = '';
        _challengePhone = null;
        _challengeEmail = null;
        _failedAttempts = 0;
        _stopCountdown();
        _emit(
          _state.copyWith(
            stage: AuthStage.choice,
            busy: AuthBusy.none,
            clearError: true,
            clearResend: true,
            autofillActive: false,
            clearHandoff: true,
          ),
        );
        return true;

      case AuthStage.phoneInput:
        // Legacy stage — treat like returning to choice.
        resetToChoice();
        return true;

      case AuthStage.confirm:
        resetToChoice();
        return true;

      case AuthStage.choice:
        return false;
    }
  }

  void resetToChoice() {
    _begin();
    unawaited(_cancelSmsListener());
    _stopCountdown();
    _code = '';
    _challengePhone = null;
    _challengeEmail = null;
    _failedAttempts = 0;
    _user = null;
    _emit(AuthFlowState.initial);
  }

  /// Switch between phone and email on the choice screen.
  void useChannel(AuthChannel channel) {
    if (channel == _channel) return;
    if (!_state.canInteract) return;
    if (_state.stage != AuthStage.choice &&
        _state.stage != AuthStage.phoneInput) {
      return;
    }
    _channel = channel;
    _emit(_state.copyWith(clearError: true));
  }

  void setEmail(String raw) {
    final next = raw.replaceAll(RegExp(r'\s'), '');
    if (next == _email && _state.error == null) return;
    _email = next;
    _emit(_state.copyWith(clearError: true));
  }

  void setCountry(CountryDial country) {
    if (country.code == _country.code && country.dial == _country.dial) return;
    _country = country;
    _phoneRaw = PhoneNumbers.sanitize(_phoneRaw, country);
    _emit(_state.copyWith(clearError: true));
  }

  void setPhone(String raw) {
    final sanitized = PhoneNumbers.sanitize(raw, _country);
    if (sanitized == _phoneRaw && _state.error == null) return;
    _phoneRaw = sanitized;
    _emit(_state.copyWith(clearError: true));
  }

  void setCode(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    final next = digits.length > 6 ? digits.substring(0, 6) : digits;
    if (next == _code) return;
    _code = next;
    _emit(_state.copyWith(clearError: true));

    if (next.length == 6 && _state.canInteract) {
      unawaited(verifyCode());
    }
  }

  Future<void> _offerPhoneNumberHint() async {
    if (_phoneRaw.isNotEmpty) return;
    if (!_state.canInteract) return;

    final generation = _generation;
    final suggestion = await _phoneNumberHint();
    if (!_isCurrent(generation) || suggestion == null) return;
    if (_phoneRaw.isNotEmpty) return;

    _applyPhoneSuggestion(suggestion);
  }

  /// Applies an OS-suggested number. Prefer keeping the user's selected country
  /// when the national digits are already valid for it — OEMs often tag Indian
  /// SIMs as +44, which used to flip the flag incorrectly.
  void _applyPhoneSuggestion(String suggestion) {
    final trimmed = suggestion.trim();
    if (trimmed.startsWith('+')) {
      final split = PhoneNumbers.splitE164(trimmed);
      if (split != null) {
        final asCurrent = PhoneNumbers.validate(split.national, _country);
        if (asCurrent.isValid) {
          _phoneRaw = split.national;
        } else {
          _country = split.country;
          _phoneRaw = split.national;
        }
      } else {
        _phoneRaw = PhoneNumbers.sanitize(trimmed, _country);
      }
    } else {
      _phoneRaw = PhoneNumbers.sanitize(trimmed, _country);
    }
    _emit(_state.copyWith(clearError: true));
  }

  // ── Phone OTP ───────────────────────────────────────────────────────────

  /// Sends the first code. Repeat taps while a request is in flight are
  /// ignored, so five taps produce one SMS.
  Future<void> sendCode() => _deliverCode(isResend: false);

  Future<void> resendCode() {
    if (!_state.canResend) return Future.value();
    return _deliverCode(isResend: true);
  }

  Future<void> _deliverCode({required bool isResend}) async {
    if (!_state.canInteract) return;
    if (_channel == AuthChannel.email) return _deliverEmailCode(isResend);

    final input = phoneInput;
    // The button is already disabled, but never trust the UI alone.
    if (!input.isValid) {
      _emit(
        _state.copyWith(error: input.error ?? 'Enter a valid mobile number.'),
      );
      return;
    }

    final generation = _begin();
    final e164 = input.e164;
    _emit(
      _state.copyWith(
        busy: isResend ? AuthBusy.resendingCode : AuthBusy.sendingCode,
        clearError: true,
      ),
    );

    // Start listening before the request, or the SMS can land while nothing
    // is watching for it.
    final autofill = _awaitSmsCode();

    try {
      final challenge = await _repo.requestPhoneCode(e164);
      if (!_isCurrent(generation)) return;

      _challengePhone = e164;
      _challengeEmail = null;
      _failedAttempts = 0;
      if (!isResend) _code = '';

      _emit(
        _state.copyWith(
          stage: AuthStage.otpVerify,
          busy: AuthBusy.none,
          clearError: true,
          maskedDestination: challenge.maskedDestination,
          resendAvailableAt: DateTime.now().add(challenge.resendAfter),
          autofillActive: OtpAutofill.isSupported,
        ),
      );
      _startCountdown();
      unawaited(_applyRetrievedCode(generation, autofill));
    } catch (error) {
      // Cooldown is only restarted on a successful send, so a failed resend
      // leaves the previous countdown untouched.
      unawaited(_cancelSmsListener());
      unawaited(autofill.catchError((_) => null));
      _fail(generation, error);
    }
  }

  Future<void> _deliverEmailCode(bool isResend) async {
    if (!isEmailValid) {
      _emit(_state.copyWith(error: 'Enter a valid email address.'));
      return;
    }

    final generation = _begin();
    final address = _email;
    _emit(
      _state.copyWith(
        busy: isResend ? AuthBusy.resendingCode : AuthBusy.sendingCode,
        clearError: true,
      ),
    );

    try {
      final challenge = await _repo.requestEmailCode(address);
      if (!_isCurrent(generation)) return;

      _challengeEmail = address;
      _challengePhone = null;
      _failedAttempts = 0;
      if (!isResend) _code = '';

      _emit(
        _state.copyWith(
          stage: AuthStage.otpVerify,
          busy: AuthBusy.none,
          clearError: true,
          maskedDestination: challenge.maskedDestination,
          resendAvailableAt: DateTime.now().add(challenge.resendAfter),
          autofillActive: false,
        ),
      );
      _startCountdown();
    } catch (error) {
      _fail(generation, error);
    }
  }

  /// Applies an OS-retrieved code once OTP entry is actually on screen. The
  /// listener starts earlier than this so no message is missed.
  Future<void> _applyRetrievedCode(
    int generation,
    Future<String?> pending,
  ) async {
    final code = await pending;
    if (!_isCurrent(generation) || code == null) return;
    if (_state.stage != AuthStage.otpVerify) return;
    setCode(code);
  }

  /// Verifies the current code. Safe to call from auto-submit and a manual tap
  /// simultaneously — the second call is dropped.
  Future<void> verifyCode() async {
    if (!_state.canInteract) return;
    if (!isCodeComplete) return;

    final e164 = _challengePhone;
    final emailAddress = _challengeEmail;
    final viaEmail = _channel == AuthChannel.email;
    if ((viaEmail && emailAddress == null) || (!viaEmail && e164 == null)) {
      _emit(_state.copyWith(error: 'Request a new code to continue.'));
      return;
    }

    final generation = _begin();
    final submitted = _code;
    _emit(_state.copyWith(busy: AuthBusy.verifyingCode, clearError: true));

    try {
      final user = viaEmail
          ? await _repo.verifyEmailCode(email: emailAddress!, code: submitted)
          : await _repo.verifyPhoneCode(e164: e164!, code: submitted);
      if (!_isCurrent(generation)) return;

      unawaited(_cancelSmsListener());
      _stopCountdown();
      _user = user;
      _emit(
        _state.copyWith(
          busy: AuthBusy.none,
          clearError: true,
          autofillActive: false,
        ),
      );
    } catch (error) {
      if (!_isCurrent(generation)) return;
      // Clear a rejected code so the field is ready for another try.
      _code = '';
      final kind = describeAuthError(error).kind;
      if (kind == AuthFailureKind.invalidCode) {
        _failedAttempts++;
      } else if (kind == AuthFailureKind.tooManyAttempts) {
        _failedAttempts = maxCodeAttempts;
      }
      _fail(generation, error);
    }
  }

  // ── Social providers ────────────────────────────────────────────────────

  Future<void> signInWithGoogle({bool switchAccount = false}) {
    return _runProvider(
      AuthProviderKind.google,
      label: 'Google',
      credential: () => _googleCredential(switchAccount: switchAccount),
      exchange: _repo.signInWithGoogle,
    );
  }

  Future<void> signInWithApple() {
    return _runProvider(
      AuthProviderKind.apple,
      label: 'Apple',
      credential: _appleCredential,
      exchange: _repo.signInWithApple,
    );
  }

  Future<void> signInWithFacebook() {
    return _runProvider(
      AuthProviderKind.facebook,
      label: 'Facebook',
      credential: _facebookCredential,
      exchange: _repo.signInWithFacebook,
    );
  }

  /// Shared provider flow.
  ///
  /// The app enters *handoff* before launching the sheet: taps are ignored but
  /// no loader is drawn, because the provider — not the app — owns the screen.
  /// The loader only appears once a credential is being exchanged with the
  /// backend, which is real app work.
  Future<void> _runProvider(
    AuthProviderKind kind, {
    required String label,
    required CredentialProvider credential,
    required Future<AuthUser> Function(String token) exchange,
  }) async {
    if (!_state.canInteract) return;

    final generation = _begin();
    _emit(
      _state.copyWith(
        handoffProvider: kind,
        busy: AuthBusy.none,
        clearError: true,
      ),
    );

    String token;
    try {
      token = await credential();
    } catch (error) {
      _fail(generation, error);
      return;
    }

    // The user may have navigated away while the sheet was open.
    if (!_isCurrent(generation)) return;

    _emit(
      _state.copyWith(
        busy: AuthBusy.exchangingCredential,
        exchangingProvider: kind,
        clearHandoff: true,
      ),
    );

    try {
      final user = await exchange(token);
      if (!_isCurrent(generation)) return;

      _user = user;
      _emit(
        _state.copyWith(
          stage: AuthStage.confirm,
          busy: AuthBusy.none,
          clearExchanging: true,
          clearError: true,
          confirmProvider: label,
          confirmLabel: user.displayLabel,
        ),
      );
    } catch (error) {
      // Provider succeeded but our session did not: drop the provider session
      // so a retry re-prompts instead of silently reusing a stale credential.
      unawaited(_signOutProvider(kind));
      _fail(generation, error);
    }
  }

  Future<void> _signOutProvider(AuthProviderKind kind) async {
    switch (kind) {
      case AuthProviderKind.google:
        await NytoGoogleAuth.signOut();
      case AuthProviderKind.facebook:
        await NytoFacebookAuth.signOut();
      case AuthProviderKind.apple:
      case AuthProviderKind.phone:
        break;
    }
  }

  // ── Countdown ───────────────────────────────────────────────────────────

  void _startCountdown() {
    _stopCountdown();
    _countdown = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_disposed) {
        timer.cancel();
        return;
      }
      if (_state.resendCountdown == Duration.zero) {
        timer.cancel();
        _countdown = null;
      }
      notifyListeners();
    });
  }

  void _stopCountdown() {
    _countdown?.cancel();
    _countdown = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _stopCountdown();
    unawaited(_cancelSmsListener());
    super.dispose();
  }
}
