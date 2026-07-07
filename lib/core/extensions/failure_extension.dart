import 'package:flutter/material.dart';

import '../error/index.dart';
import 'context_extension.dart';

/// Maps a [Failure] onto consistent visuals and provides one-liners for showing
/// errors as snackbars/dialogs — so every feature presents errors the same way.
extension FailureX on Failure {
  IconData get icon => switch (this) {
        NetworkFailure() => Icons.wifi_off_rounded,
        TimeoutFailure() => Icons.timer_off_rounded,
        UnauthorizedFailure() => Icons.lock_outline_rounded,
        NotFoundFailure() => Icons.search_off_rounded,
        ValidationFailure() => Icons.rule_rounded,
        CacheFailure() => Icons.sd_card_alert_outlined,
        CancelledFailure() => Icons.cancel_outlined,
        ServerFailure() || UnknownFailure() => Icons.error_outline_rounded,
      };

  String get title => switch (this) {
        NetworkFailure() => 'No connection',
        TimeoutFailure() => 'Timed out',
        UnauthorizedFailure() => 'Session expired',
        NotFoundFailure() => 'Not found',
        ValidationFailure() => 'Check your input',
        CacheFailure() => 'Storage error',
        CancelledFailure() => 'Cancelled',
        ServerFailure() => 'Server error',
        UnknownFailure() => 'Something went wrong',
      };
}

/// Convenience presenters on [BuildContext].
extension FailurePresenterX on BuildContext {
  void showFailureSnackBar(Failure failure) =>
      showSnackBar(failure.displayMessage, isError: true);

  Future<void> showFailureDialog(Failure failure) {
    return showDialog<void>(
      context: this,
      builder: (ctx) => AlertDialog(
        icon: Icon(failure.icon, color: ctx.colors.error),
        title: Text(failure.title),
        content: Text(failure.displayMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}
