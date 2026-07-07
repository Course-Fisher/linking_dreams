import 'package:debug_deck/debug_deck.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../feature/home/index.dart';
import 'app_routes.dart';

abstract final class AppRouter {
  const AppRouter._();

  static final GoRouter router = GoRouter(
    initialLocation: AppRoutes.homePath,
    debugLogDiagnostics: true,
    observers: [if (DebugTools.enabled) DebugTools.routeObserver],
    redirect: _redirect,
    routes: <RouteBase>[
      GoRoute(
        path: AppRoutes.homePath,
        name: AppRoutes.home,
        builder: (context, state) => const HomeScreen(),
      ),
    ],
    errorBuilder: (context, state) => _RouteErrorScreen(error: state.error),
  );

  static String? _redirect(BuildContext context, GoRouterState state) {
    // Place auth / onboarding guards here, e.g.:
    // if (!isLoggedIn && !state.matchedLocation.startsWith('/auth')) return '/auth';
    return null;
  }
}

class _RouteErrorScreen extends StatelessWidget {
  const _RouteErrorScreen({this.error});

  final Exception? error;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Not found')),
      body: Center(child: Text(error?.toString() ?? 'Page not found')),
    );
  }
}
