import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';
import 'auth_form_status.dart';

part 'change_password_state.dart';

/// Changes the password of a user who is *already signed in* and knows their
/// current one (`POST /api/auth/change-password`). The forgot-password OTP flow
/// covers the other case.
///
/// The request always asks for other sessions to be revoked — a password change
/// is the one moment where kicking every other device off is the point.
class ChangePasswordCubit extends AppCubit<ChangePasswordState> {
  ChangePasswordCubit(this._service) : super(const ChangePasswordState());

  final AuthService _service;

  Future<void> submit({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (state.status.isSubmitting) return;
    emit(state.copyWith(status: AuthFormStatus.submitting, clearFailure: true));

    final result = await _service.changePassword(
      ChangePasswordRequest(
        currentPassword: currentPassword,
        newPassword: newPassword,
      ),
    );

    safeEmit(
      result.when(
        // `sessionEnded` means the server revoked this device along with the
        // others and handed back no replacement token — the screen turns that
        // into a "sign in again" trip rather than letting the next request 401.
        success: (outcome) => state.copyWith(
          status: AuthFormStatus.success,
          sessionEnded: outcome == PasswordChangeOutcome.sessionEnded,
        ),
        failure: (failure) =>
            state.copyWith(status: AuthFormStatus.failure, failure: failure),
      ),
    );
  }
}

/// The field a rejection belongs to, so the message can be shown where the user
/// has to fix it instead of only in a snackbar.
enum ChangePasswordField { currentPassword, newPassword }

/// A `change-password` failure, translated for the UI.
class ChangePasswordRejection {
  const ChangePasswordRejection(this.message, {this.field});

  final String message;

  /// Non-null when [message] belongs under a specific form field.
  final ChangePasswordField? field;
}

/// Maps a `change-password` failure to user-facing copy.
///
/// Better Auth answers `400` with a `code` (and a matching message); older
/// builds send only the message, so both are matched. Anything unrecognised
/// falls through to [Failure.displayMessage].
ChangePasswordRejection describeChangePasswordFailure(Failure failure) {
  if (failure case ServerFailure(
    :final statusCode,
    :final code,
    :final message,
  ) when statusCode == 400) {
    final signal = '${code ?? ''} $message'.toUpperCase();

    if (signal.contains('INVALID_PASSWORD') ||
        signal.contains('INVALID PASSWORD') ||
        signal.contains('INCORRECT PASSWORD')) {
      return const ChangePasswordRejection(
        'That current password is incorrect.',
        field: ChangePasswordField.currentPassword,
      );
    }
    // A Google-only account has no credential to re-authenticate against.
    if (signal.contains('CREDENTIAL_ACCOUNT_NOT_FOUND') ||
        signal.contains('DOES NOT HAVE A PASSWORD')) {
      return const ChangePasswordRejection(
        "This account signs in with Google, so there's no password to change.",
      );
    }
    if (signal.contains('PASSWORD_TOO_SHORT')) {
      return const ChangePasswordRejection(
        'That password is too short. Please choose a longer one.',
        field: ChangePasswordField.newPassword,
      );
    }
    if (signal.contains('PASSWORD_TOO_LONG')) {
      return const ChangePasswordRejection(
        'That password is too long. Please choose a shorter one.',
        field: ChangePasswordField.newPassword,
      );
    }
  }
  return ChangePasswordRejection(failure.displayMessage);
}
