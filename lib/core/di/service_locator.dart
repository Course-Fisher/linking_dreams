import 'dart:async';

import 'package:get_it/get_it.dart';

import '../../feature/auth/cubit/index.dart';
import '../../feature/auth/services/index.dart';
import '../../feature/home/cubit/index.dart';
import '../../feature/home/services/index.dart';
import '../error/index.dart';
import '../network/index.dart';

final GetIt locator = GetIt.instance;

Future<void> setupLocator() async {
  locator.registerLazySingleton<ErrorReporter>(
    () => const ConsoleErrorReporter(),
  );

  locator.registerLazySingleton<ConnectivityService>(
    () => const ConnectivityServiceImpl(),
  );

  // Persistent, encrypted token store so sessions survive app restarts.
  locator.registerLazySingleton<TokenStorage>(() => SecureTokenStorage());

  locator.registerLazySingleton<ApiClient>(
    () => ApiClient(
      tokens: locator<TokenStorage>(),
      connectivity: locator<ConnectivityService>(),
    ),
  );

  // ── Auth ────────────────────────────────────────────────────────────────
  locator
    ..registerLazySingleton<AuthService>(
      () => AuthServiceImpl(locator<ApiClient>(), locator<TokenStorage>()),
    )
    // Singleton: the app-wide session source of truth (drives the router).
    ..registerLazySingleton<AuthCubit>(() => AuthCubit(locator<AuthService>()))
    // Factories: one short-lived form cubit per screen.
    ..registerFactory<LoginCubit>(
      () => LoginCubit(locator<AuthService>(), locator<AuthCubit>()),
    )
    ..registerFactory<SignupCubit>(
      () => SignupCubit(locator<AuthService>(), locator<AuthCubit>()),
    )
    ..registerFactory<ForgotPasswordCubit>(
      () => ForgotPasswordCubit(locator<AuthService>()),
    );

  // ── Home ────────────────────────────────────────────────────────────────
  locator
    ..registerLazySingleton<HomeService>(
      () => HomeServiceImpl(locator<ApiClient>()),
    )
    ..registerFactory<HomeCubit>(() => HomeCubit(locator<HomeService>()));

  // Restore any persisted session in the background. The router shows the
  // splash screen until this resolves the auth status.
  unawaited(locator<AuthCubit>().bootstrap());
}
