import 'package:flutter_bloc/flutter_bloc.dart';

import '../error/index.dart';
import '../utils/index.dart';

class AppBlocObserver extends BlocObserver {
  const AppBlocObserver(this._reporter);

  final ErrorReporter _reporter;

  @override
  void onChange(BlocBase<dynamic> bloc, Change<dynamic> change) {
    super.onChange(bloc, change);
    AppLogger.d('${bloc.runtimeType} $change', name: 'BLOC');
  }

  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    _reporter.report(
      error,
      stackTrace,
      reason: 'Uncaught error in ${bloc.runtimeType}',
      context: {'bloc': bloc.runtimeType.toString()},
    );
    super.onError(bloc, error, stackTrace);
  }
}
