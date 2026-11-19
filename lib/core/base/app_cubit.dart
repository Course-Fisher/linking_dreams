import 'package:bloc/bloc.dart';

/// Base class for every cubit in the app. Extend this instead of [Cubit]
/// directly to get [safeEmit] and guard against the classic *emit-after-close*
/// crash.
///
/// A cubit that `await`s async work (a network/DB call) and then emits can be
/// closed mid-flight — e.g. the user navigates away while the request is in
/// flight. Calling `emit` after `close()` throws
/// `StateError: Cannot emit new states after calling close`, which then surfaces
/// as an "uncaught" error report for an ordinary user action.
///
/// ```dart
/// class HomeCubit extends AppCubit<HomeState> {
///   HomeCubit(this._service) : super(const HomeState());
///
///   Future<void> load() async {
///     emit(state.copyWith(status: HomeStatus.loading));
///     final result = await _service.fetch();
///     safeEmit(result.when(...)); // no-op if closed during fetch
///   }
/// }
/// ```
abstract class AppCubit<State> extends Cubit<State> {
  AppCubit(super.initialState);

  /// Emits [state] only if this cubit is still open.
  ///
  /// Dart is single-threaded, so the [isClosed] check and the [emit] it guards
  /// run as one uninterruptible step (no `await` between them) — making this
  /// race-free rather than merely "usually works". Call it after **every**
  /// `await`, immediately before emitting.
  void safeEmit(State state) {
    if (!isClosed) emit(state);
  }
}
