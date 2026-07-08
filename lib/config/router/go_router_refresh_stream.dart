import 'dart:async';

import 'package:flutter/foundation.dart';

/// Bridges a cubit/bloc [Stream] to the [Listenable] that go_router's
/// `refreshListenable` expects. Every emission re-runs the router's redirect,
/// so an auth-status change instantly moves the user between the auth screens
/// and the app.
class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    notifyListeners();
    _subscription = stream.asBroadcastStream().listen(
      (_) => notifyListeners(),
    );
  }

  late final StreamSubscription<dynamic> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
