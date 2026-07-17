import '../../../core/index.dart';
import '../../auth/cubit/auth_cubit.dart';
import '../../home/models/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'wishlist_state.dart';

/// App-wide wishlist state. Registered as a singleton so the Home course cards
/// and the Wishlist tab share one source of truth — toggling a heart anywhere
/// updates everywhere. Toggles are optimistic and roll back on failure.
class WishlistCubit extends AppCubit<WishlistState> {
  WishlistCubit(this._service, this._auth) : super(const WishlistState());

  final WishlistService _service;
  final AuthCubit _auth;

  /// The wishlist is per-account, so it only exists for a signed-in user.
  /// Guests have none — calling the endpoint would just 401.
  bool get _isAuthenticated => _auth.state.isAuthenticated;

  bool isWishlisted(int courseId) =>
      state.items.any((item) => item.course.id == courseId);

  /// Loads the wishlist once (no-op if already loaded/loading).
  Future<void> ensureLoaded() async {
    if (state.status == WishlistStatus.initial) await load();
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
        success: (items) => state.copyWith(
          status: WishlistStatus.success,
          items: items,
        ),
        failure: (failure) => state.copyWith(
          status: WishlistStatus.failure,
          failure: failure,
        ),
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
}
