import 'dart:async';

import '../../../core/index.dart';
import '../../auth/cubit/auth_cubit.dart';
import '../../home/models/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'wishlist_state.dart';

/// App-wide wishlist state. Registered as a singleton so the Home course cards
/// and the Wishlist tab share one source of truth — toggling a heart anywhere
/// updates everywhere. Toggles are optimistic and roll back on failure.
///
/// Loading is driven by the **auth session**, not by the widget tree. It used
/// to depend solely on someone calling [ensureLoaded] from a `build`, which
/// meant the fetch only happened if the navigation shell happened to rebuild
/// after sign-in — so on the runs where it didn't, every heart in the app read
/// "not saved" and the Wishlist tab sat empty until a manual pull-to-refresh.
/// Mirrors how [NotificationCubit] manages its own session.
class WishlistCubit extends AppCubit<WishlistState> {
  WishlistCubit(this._service, this._auth) : super(const WishlistState()) {
    _authSubscription = _auth.stream.listen(_onAuthChanged);
    // The stream only reports *changes*. This is a lazy singleton, so by the
    // time anything resolves it the session is usually already live and there
    // is no change left to wait for — fetch straight away.
    if (_isAuthenticated) unawaited(ensureLoaded());
  }

  final WishlistService _service;
  final AuthCubit _auth;

  StreamSubscription<AuthState>? _authSubscription;

  /// The wishlist is per-account, so it only exists for a signed-in user.
  /// Guests have none — calling the endpoint would just 401.
  bool get _isAuthenticated => _auth.state.isAuthenticated;

  bool isWishlisted(int courseId) =>
      state.items.any((item) => item.course.id == courseId);

  void _onAuthChanged(AuthState auth) {
    if (auth.isAuthenticated) {
      unawaited(ensureLoaded());
      return;
    }
    // Signed out, or the session died on a 401 elsewhere. Drop the previous
    // account's saved courses so the next user doesn't inherit them, and so a
    // fresh sign-in refetches instead of finding a non-`initial` status.
    if (state.status != WishlistStatus.initial) reset();
  }

  /// Loads the wishlist once. Safe to call from `build` — a load already in
  /// flight or already finished is a no-op.
  Future<void> ensureLoaded() async {
    if (state.status == WishlistStatus.loading ||
        state.status == WishlistStatus.success) {
      return;
    }
    // A previous failure is worth retrying: a network blip at launch would
    // otherwise leave every heart in the app wrong until the user happened to
    // open the Wishlist tab and pull to refresh.
    await load();
  }

  /// Drops the cached wishlist back to the initial state — called on sign-out so
  /// the next user doesn't inherit the previous account's saved courses.
  void reset() => safeEmit(const WishlistState());

  Future<void> load() async {
    // Guests have no wishlist — never hit `/wishlists` unless signed in.
    if (!_isAuthenticated) return;
    emit(state.copyWith(status: WishlistStatus.loading));
    final result = await _service.fetchWishlist();
    safeEmit(
      result.when(
        // A course the admin pulled from the app goes, even from here. A
        // **sold-out** one stays, marked on its card: the student chose to
        // save it, and silently deleting their saved item is worse than
        // telling them it filled up. Discovery surfaces drop both.
        success: (items) => state.copyWith(
          status: WishlistStatus.success,
          items: [
            for (final item in items)
              if (!item.course.isHiddenFromApp) item,
          ],
        ),
        failure: (failure) =>
            state.copyWith(status: WishlistStatus.failure, failure: failure),
      ),
    );
  }

  /// Adds or removes [course] from the wishlist, updating the UI immediately.
  Future<void> toggle(CourseModel course) async {
    // Saving requires an account — don't fire the write endpoint for guests.
    if (!_isAuthenticated) return;
    final existing = state.items
        .where((item) => item.course.id == course.id)
        .firstOrNull;
    if (existing != null) {
      await _remove(existing);
    } else {
      await _add(course);
    }
  }

  Future<void> _add(CourseModel course) async {
    // Optimistic: show it saved right away with a temporary entry id.
    final optimistic = WishlistItemModel(id: -course.id, course: course);
    emit(state.copyWith(items: [optimistic, ...state.items]));

    final result = await _service.addToWishlist(course.id);
    result.when(
      success: (created) {
        // Swap the temp entry for the server one (so removal later has a real id).
        final items = [
          for (final item in state.items)
            if (item.course.id == course.id) created else item,
        ];
        safeEmit(state.copyWith(items: items));
      },
      failure: (failure) => safeEmit(
        state
            .copyWith(
              items: state.items
                  .where((item) => item.course.id != course.id)
                  .toList(),
            )
            .withFeedback("Couldn't save to wishlist"),
      ),
    );
  }

  Future<void> _remove(WishlistItemModel item) async {
    final previous = state.items;
    // Optimistic removal.
    emit(
      state.copyWith(
        items: previous
            .where((existing) => existing.course.id != item.course.id)
            .toList(),
      ),
    );

    // A negative id means the add is still in flight / never persisted — the
    // optimistic removal is all we can safely do.
    if (item.id < 0) return;

    final result = await _service.removeFromWishlist(item.id);
    result.when(
      success: (_) {},
      failure: (failure) => safeEmit(
        state.copyWith(items: previous).withFeedback("Couldn't remove course"),
      ),
    );
  }

  @override
  Future<void> close() async {
    await _authSubscription?.cancel();
    return super.close();
  }
}
