import 'package:get_it/get_it.dart';

import '../../feature/course/cubit/index.dart';
import '../../feature/course/services/index.dart';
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

  locator.registerLazySingleton<ApiClient>(
    () => ApiClient(
      tokenProvider: () async => null,
      connectivity: locator<ConnectivityService>(),
    ),
  );
  locator
    ..registerLazySingleton<HomeService>(
      () => HomeServiceImpl(locator<ApiClient>()),
    )
    ..registerFactory<HomeCubit>(() => HomeCubit(locator<HomeService>()))
    ..registerFactory<SearchCubit>(() => SearchCubit(locator<HomeService>()))
    ..registerFactory<CourseDetailCubit>(
      () => CourseDetailCubit(locator<HomeService>()),
    );

  locator
    ..registerLazySingleton<CourseService>(
      () => CourseServiceImpl(locator<ApiClient>()),
    )
    ..registerFactory<SectionsCubit>(
      () => SectionsCubit(locator<CourseService>()),
    )
    ..registerFactory<SectionDetailCubit>(
      () => SectionDetailCubit(locator<CourseService>()),
    )
    ..registerFactory<LessonDetailCubit>(
      () => LessonDetailCubit(locator<CourseService>()),
    )
    ..registerFactory<ReviewsCubit>(
      () => ReviewsCubit(locator<CourseService>()),
    )
    ..registerFactory<AnnouncementsCubit>(
      () => AnnouncementsCubit(locator<CourseService>()),
    )
    ..registerFactory<ResourcesCubit>(
      () => ResourcesCubit(locator<CourseService>()),
    );
}
