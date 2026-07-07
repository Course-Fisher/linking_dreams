import 'package:get_it/get_it.dart';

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

  locator.registerLazySingleton<TokenStorage>(() => InMemoryTokenStorage());

  locator.registerLazySingleton<ApiClient>(
    () => ApiClient(
      tokens: locator<TokenStorage>(),
      connectivity: locator<ConnectivityService>(),
    ),
  );
  locator
    ..registerLazySingleton<HomeService>(
      () => HomeServiceImpl(locator<ApiClient>()),
    )
    ..registerFactory<HomeCubit>(() => HomeCubit(locator<HomeService>()));
}
