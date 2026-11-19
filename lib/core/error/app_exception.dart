/// Typed exceptions thrown by the lower layers (data sources, parsers, local
/// storage). These are *internal* — the mapping boundary converts them into a
/// [Failure] before they reach cubits/UI. Throw these instead of raw `Exception`
/// so the mapper can produce a meaningful, user-facing message.
sealed class AppException implements Exception {
  const AppException(this.message, [this.cause, this.stackTrace]);

  final String message;
  final Object? cause;
  final StackTrace? stackTrace;

  @override
  String toString() => '$runtimeType: $message';
}

/// A response body (or local data) could not be parsed into a model.
final class ParseException extends AppException {
  const ParseException([
    super.message = 'Failed to parse data.',
    super.cause,
    super.stackTrace,
  ]);
}

/// Reading or writing local storage / cache failed.
final class CacheException extends AppException {
  const CacheException([
    super.message = 'A local storage error occurred.',
    super.cause,
  ]);
}

/// A precondition wasn't met (e.g. missing auth token, invalid state).
final class PreconditionException extends AppException {
  const PreconditionException(super.message);
}
