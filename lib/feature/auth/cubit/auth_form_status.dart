/// Lifecycle of a one-shot auth form submission (login, signup, forgot-password).
/// Shared by the form cubits so their views can switch on the same states.
enum AuthFormStatus { idle, submitting, success, failure }

extension AuthFormStatusX on AuthFormStatus {
  bool get isSubmitting => this == AuthFormStatus.submitting;
  bool get isSuccess => this == AuthFormStatus.success;
  bool get isFailure => this == AuthFormStatus.failure;
}
