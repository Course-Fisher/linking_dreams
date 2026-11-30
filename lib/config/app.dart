import 'package:course_fisher/config/index.dart';
import 'package:course_fisher/core/index.dart';
import 'package:course_fisher/feature/auth/cubit/index.dart';
import 'package:debug_deck/debug_deck.dart';
import 'package:flutter/foundation.dart';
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
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(375, 812),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, child) {
        return ValueListenableBuilder<ThemeMode>(
          valueListenable: locator<ThemeModeController>(),
          builder: (context, themeMode, _) => MaterialApp.router(
            title: AppConstants.appName,
            debugShowCheckedModeBanner: false,
            theme: lightTheme(context),
            darkTheme: darkTheme(context),
            // Follows the phone by default; Profile → Settings → Appearance
            // overrides it.
            themeMode: themeMode,
            routerConfig: AppRouter.router,
            builder: (context, child) {
              final content = DismissKeyboardOnTap(
                child: child ?? const SizedBox.shrink(),
              );
              // Const-folded away in release, so the debug overlay host is not in
              // the shipped widget tree at all — not merely inert inside it.
              return kDebugMode ? DebugToolsHost(child: content) : content;
            },
          ),
        );
      },
    );
  }
}

/// Tapping anywhere outside a focused field dismisses the keyboard, app-wide.
///
/// Flutter only unfocuses on an outside tap on desktop; on mobile a `TextField`
/// keeps focus until something else claims it, so without this every form in
/// the app would need its own `GestureDetector` — and the ones that lacked it
/// trapped the user behind a keyboard they couldn't dismiss.
///
/// Sitting inside `MaterialApp.builder` puts it above the `Navigator`, so it
/// covers every route, dialog and bottom sheet in one place.
///
/// [HitTestBehavior.translucent] lets the tap continue on to whatever is under
/// it. Both this recognizer and any inner one (a button, a list row) enter the
/// gesture arena, and the arena resolves in favour of the *innermost* — so
/// controls keep working, and only taps on inert space dismiss the keyboard.
/// Drags and scrolls never trigger it, because this listens for taps alone.
class DismissKeyboardOnTap extends StatelessWidget {
  const DismissKeyboardOnTap({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      // `primaryFocus` rather than `FocusScope.of(context)`: this context sits
      // above the Navigator, so its own scope isn't the one holding the field.
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: child,
    );
  }
}
