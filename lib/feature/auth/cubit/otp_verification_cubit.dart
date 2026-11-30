import 'dart:async';

import '../../../core/index.dart';
import '../../profile/cubit/preferences_prompt_gate.dart';
import '../models/index.dart';
import '../services/index.dart';
import 'auth_cubit.dart';
import 'auth_form_status.dart';

part 'otp_verification_state.dart';

/// Drives the 6-digit OTP screen shown after sign-up and password-reset.
///
/// It always owns *sending* the code (on open) and *resending* it on a 30-second
/// cooldown. What "submit" does depends on [purpose]:
///
///  * [OtpPurpose.signup] — [verify] redeems the code (`verify-email`) and, on
///    success, signs the user in via [AuthCubit]; the router then routes Home.
///  * [OtpPurpose.passwordReset] — there is no standalone verify endpoint, so the
///    screen hands the code to the reset-password screen (the code is verified
///    together with the new password). [verify] is unused for this purpose.
class OtpVerificationCubit extends AppCubit<OtpVerificationState> {
  OtpVerificationCubit(
    this._service,
    this._auth, {
    required this.email,
    required this.purpose,
  }) : super(const OtpVerificationState());

  final AuthService _service;
  final AuthCubit _auth;
  final String email;
  final OtpPurpose purpose;

  /// Number of digits in the code.
  static const int otpLength = 6;

  /// Seconds the user must wait before "Resend" is enabled again.
  static const int resendCooldown = 30;

  Timer? _cooldownTimer;

  /// Sends the first code when the screen opens. Idempotent so a rebuild can't
  /// fire a duplicate request.
  Future<void> sendInitialCode() {
    if (state.hasRequestedCode) return Future.value();
    return _send();
  }

  /// Re-sends the code. No-ops while a send is in flight or during cooldown.
  Future<void> resend() {
    if (state.isSending || state.resendSeconds > 0) return Future.value();
    return _send();
  }

  Future<void> _send() async {
    emit(
      state.copyWith(
        isSending: true,
        hasRequestedCode: true,
        clearFailure: true,
      ),
    );

    final result = await switch (purpose) {
      OtpPurpose.signup => _service.sendVerificationOtp(
        SendVerificationOtpRequest(email: email),
      ),
      OtpPurpose.passwordReset => _service.requestPasswordResetOtp(
        RequestPasswordResetOtpRequest(email: email),
      ),
    };
    if (isClosed) return;

    result.when(
      success: (_) {
        emit(state.copyWith(isSending: false));
        _startCooldown();
      },
      failure: (failure) =>
          emit(state.copyWith(isSending: false, failure: failure)),
    );
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    emit(state.copyWith(resendSeconds: resendCooldown));
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final next = state.resendSeconds - 1;
      if (next <= 0) {
        timer.cancel();
        safeEmit(state.copyWith(resendSeconds: 0));
      } else {
        safeEmit(state.copyWith(resendSeconds: next));
      }
    });
  }

  /// Sign-up only: verify [code] and, on success, sign the user in. Ignored
  /// unless it's a complete code and no verify is already in flight, so the
  /// auto-submit-on-complete can't double-fire.
  Future<void> verify(String code) async {
    assert(purpose == OtpPurpose.signup, 'verify() is sign-up only');
    if (state.status.isSubmitting || code.length != otpLength) return;

    emit(state.copyWith(status: AuthFormStatus.submitting, clearFailure: true));

    // verify-email verifies the code AND returns a session (auto sign-in), so on
    // success we sign the user in straight from the response — the router routes
    // Home. No separate get-session call needed.
    final result = await _service.verifyEmailOtp(
      VerifyEmailOtpRequest(email: email, otp: code),
    );

    safeEmit(
      result.when(
        success: (session) {
          // Brand-new account: ask the router to show the one-time category
          // preferences onboarding. Set BEFORE onAuthenticated so the very
          // first redirect already routes there (no Home flash).
          locator<PreferencesPromptGate>().request(userId: session.user.id);
          _auth.onAuthenticated(session.user);
          return state.copyWith(status: AuthFormStatus.success);
        },
        failure: (failure) =>
            state.copyWith(status: AuthFormStatus.failure, failure: failure),
      ),
    );
  }

  @override
  Future<void> close() {
    _cooldownTimer?.cancel();
    return super.close();
  }
}
