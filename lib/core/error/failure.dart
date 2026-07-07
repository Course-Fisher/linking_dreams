import 'package:freezed_annotation/freezed_annotation.dart';

part 'failure.freezed.dart';

/// A normalised, UI-friendly representation of anything that can go wrong.
///
/// Lower layers throw [AppException]s or Dio errors; the mapping boundary
/// (`failure_mapper.dart`) turns those into one of these variants so cubits and
/// widgets never depend on Dio or platform exceptions. Every variant exposes a
/// safe [displayMessage] for the UI.
@freezed
sealed class Failure with _$Failure {
  const Failure._();

  /// No connectivity / socket errors.
  const factory Failure.network([String? message]) = NetworkFailure;

  /// Request exceeded the configured timeout.
  const factory Failure.timeout([String? message]) = TimeoutFailure;

  /// A generic 4xx/5xx from the server with a message and optional [code].
  const factory Failure.server({
    required int statusCode,
    required String message,
    String? code,
  }) = ServerFailure;

  /// 422 / form validation errors keyed by field name.
  const factory Failure.validation({
    required Map<String, List<String>> errors,
    String? message,
  }) = ValidationFailure;

  /// 401 / 403 — session expired or insufficient permissions.
  const factory Failure.unauthorized([String? message]) = UnauthorizedFailure;

  /// 404 — resource not found.
  const factory Failure.notFound([String? message]) = NotFoundFailure;

  /// Request was cancelled (e.g. widget disposed, cancel token).
  const factory Failure.cancelled([String? message]) = CancelledFailure;

  /// Local storage / cache read/write problems.
  const factory Failure.cache([String? message]) = CacheFailure;

  /// Anything unexpected (parsing, programming errors, unknown).
  const factory Failure.unknown([String? message]) = UnknownFailure;

  /// A human-readable message safe to surface in the UI.
  String get displayMessage => switch (this) {
        NetworkFailure(:final message) =>
          message ?? 'No internet connection. Please check your network.',
        TimeoutFailure(:final message) =>
          message ?? 'The request timed out. Please try again.',
        ServerFailure(:final message) => message,
        ValidationFailure(:final message) =>
          message ?? 'Please correct the highlighted fields.',
        UnauthorizedFailure(:final message) =>
          message ?? 'Your session has expired. Please sign in again.',
        NotFoundFailure(:final message) =>
          message ?? 'We couldn\'t find what you were looking for.',
        CancelledFailure(:final message) => message ?? 'Request cancelled.',
        CacheFailure(:final message) =>
          message ?? 'Couldn\'t read locally stored data.',
        UnknownFailure(:final message) =>
          message ?? 'Something went wrong. Please try again.',
      };

  /// The first validation error for [field], or null. Handy for form fields:
  /// `decoration: InputDecoration(errorText: failure?.errorFor('email'))`.
  String? errorFor(String field) => switch (this) {
        ValidationFailure(:final errors) =>
          (errors[field]?.isNotEmpty ?? false) ? errors[field]!.first : null,
        _ => null,
      };

  /// Whether retrying the same action might succeed (network/timeout/server).
  bool get isRetryable => switch (this) {
        NetworkFailure() ||
        TimeoutFailure() ||
        UnknownFailure() =>
          true,
        ServerFailure(:final statusCode) => statusCode >= 500,
        _ => false,
      };
}
