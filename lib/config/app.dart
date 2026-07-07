import 'package:debug_deck/debug_deck.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:linking_dreams/config/index.dart';
import 'package:linking_dreams/core/index.dart';

/// Root widget. Wraps the app in [ScreenUtilInit] (so `.sp/.w/.h/.r` resolve),
/// then wires the ported light/dark themes and the router into a single
/// [MaterialApp.router].
class App extends StatelessWidget {
  const App({super.key});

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
