// // Smoke test for the app shell.
// //
// // Swaps the network-backed repository for a fake via the service locator so
// // the test exercises the widget tree without real HTTP. This also shows how
// // the layered architecture stays easy to test.
// import 'package:flutter_test/flutter_test.dart';

// import 'package:linking_dreams/config/config.dart';
// import 'package:linking_dreams/feature/home/data/home_repository.dart';
// import 'package:linking_dreams/feature/home/models/dream.dart';

// class _FakeHomeRepository implements HomeRepository {
//   @override
//   Future<Result<List<Dream>>> fetchDreams() async =>
//       const Result.success(<Dream>[]);
// }

// void main() {
//   setUpAll(() async {
//     AppConfig.init(AppFlavor.dev);
//     await setupLocator();
//     // Override the real repository with the fake.
//     sl.unregister<HomeRepository>();
//     sl.registerLazySingleton<HomeRepository>(_FakeHomeRepository.new);
//   });

//   testWidgets('App builds and shows the home app bar', (tester) async {
//     await tester.pumpWidget(const App());
//     await tester.pumpAndSettle();

//     expect(find.text('Linking Dreams'), findsOneWidget);
//     expect(find.text('No dreams yet.'), findsOneWidget);
//   });
// }
