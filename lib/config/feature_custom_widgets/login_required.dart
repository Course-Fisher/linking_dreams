import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/extensions/index.dart';
import '../router/app_routes.dart';
import 'premium_empty_view.dart';

/// A reusable full-screen gate for login-only surfaces (My Learning, Wishlist,
/// Profile). Guests see this — a tinted lock, a message and a Log in button
/// that routes to the login screen — instead of a 401 error.
class LoginRequiredView extends StatelessWidget {
  const LoginRequiredView({
    super.key,
    this.title = 'Sign in to continue',
    required this.message,
    this.icon = Icons.lock_outline_rounded,
  });

  final String title;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return PremiumEmptyView(
      icon: icon,
      title: title,
      message: message,
      actionLabel: 'Log in',
      // `go`, not `push`: the auth flow is redirect-driven. Pushing login onto
      // the shell leaves it stranded on top after sign-in (the guard swaps the
      // underlying route to /home but can't pop an imperative page). Replacing
      // the stack lets the redirect cleanly move login → home on success.
      onAction: () => context.goNamed(AppRoutes.login),
    );
  }
}

/// Shows a "log in to …" notice, then routes to the login screen. Use for
/// login-only *actions* triggered by a guest (e.g. saving to the wishlist).
Future<void> promptLogin(
  BuildContext context, {
  String message = 'Log in to continue',
}) {
  return context.showSnackBarThen(
    message,
    // See LoginRequiredView: enter the auth flow with `go` so the post-login
    // redirect can move the user into the app instead of stranding login on top.
    action: () => context.goNamed(AppRoutes.login),
  );
}
