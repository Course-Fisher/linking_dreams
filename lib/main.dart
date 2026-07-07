import 'config/index.dart';
import 'core/index.dart';

void main() {
  // Runs the app inside a guarded zone: Flutter, platform, async and bloc
  // errors are all funnelled to the ErrorReporter. See core/bootstrap.dart.
  bootstrap(() async {
    // Choose the flavor here (or pass via --dart-define and read it).
    AppConfig.init(AppFlavor.dev);

    await setupLocator();

    return const App();
  });
}
