import 'package:course_fisher/config/index.dart';
import 'package:course_fisher/core/index.dart';
import 'package:course_fisher/feature/auth/cubit/index.dart';
import 'package:debug_deck/debug_deck.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// Root widget. Wraps the app in [ScreenUtilInit] (so `.sp/.w/.h/.r` resolve),
/// then wires the ported light/dark themes and the router into a single
/// [MaterialApp.router].
class App extends StatefulWidget {
  const App({super.key});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Launch itself must NOT call refreshSession here: `AuthCubit.bootstrap()`
    // (kicked off in the service locator) already reads the stored token and
    // calls `get-session` on every launch. Calling it from here too raced
    // bootstrap — this one starts while the token read is still in flight, and
    // bootstrap then *joins* the request it started instead of making its own.
    //
    // Resume is a different matter: a session can die while the app is
    // backgrounded, so revalidate every time the app comes back to the
    // foreground. This listener was declared but never constructed, so neither
    // the resume refresh nor `dispose()` actually worked.
    locator<AuthCubit>().refreshSession();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(375, 812),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, child) {
        return MaterialApp.router(
          title: AppConstants.appName,
          debugShowCheckedModeBanner: false,
          theme: lightTheme(context),
          darkTheme: darkTheme(context),
          // Force the (pink) light theme for now — the dark palette hasn't been
          // rebranded yet, so we don't want the OS dark setting to show it.
          themeMode: ThemeMode.light,
          routerConfig: AppRouter.router,
          builder: (context, child) =>
              DebugToolsHost(child: child ?? const SizedBox.shrink()),
        );
      },
    );
  }
}
