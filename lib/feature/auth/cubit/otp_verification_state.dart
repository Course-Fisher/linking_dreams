part of 'otp_verification_cubit.dart';

class OtpVerificationState {
  const OtpVerificationState({
    this.status = AuthFormStatus.idle,
    this.isSending = false,
    this.hasRequestedCode = false,
    this.resendSeconds = 0,
    this.failure,
  });

  /// Lifecycle of the *verify* request.
  final AuthFormStatus status;

  /// A send/resend request is in flight.
  final bool isSending;

  /// The first code has been requested (guards [sendInitialCode]).
  final bool hasRequestedCode;

  /// Seconds remaining before "Resend" is enabled (0 = enabled).
  final int resendSeconds;

  final Failure? failure;

  bool get canResend => !isSending && resendSeconds == 0;

  OtpVerificationState copyWith({
    AuthFormStatus? status,
    bool? isSending,
    bool? hasRequestedCode,
    int? resendSeconds,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return OtpVerificationState(
      status: status ?? this.status,
      isSending: isSending ?? this.isSending,
      hasRequestedCode: hasRequestedCode ?? this.hasRequestedCode,
      resendSeconds: resendSeconds ?? this.resendSeconds,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }
}
