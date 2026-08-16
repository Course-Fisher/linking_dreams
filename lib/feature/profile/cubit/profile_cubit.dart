import 'dart:async';

import '../../../core/index.dart';
import '../../auth/cubit/auth_cubit.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'profile_state.dart';

/// Owns the signed-in student's profile + learning preferences. Registered as a
/// singleton so the Profile tab, Edit Profile and Preferences screens all read
/// and mutate the same source of truth.
///
/// ## Why the header appears instantly
/// The profile header renders name, email, avatar, account type and bio — and
/// `AuthUser` already carries every one of them. `AuthCubit` restores that user
/// from its secure on-disk cache during launch, before any request goes out, so
/// the data is in memory long before the Profile tab is opened.
///
/// This cubit therefore paints from the session user first and treats
/// `GET /students/me` as a *refresh* rather than a gate. The screen used to sit
/// on a 232px shimmer for the length of two round trips while holding the
/// answer the whole time.
class ProfileCubit extends AppCubit<ProfileState> {
  ProfileCubit(this._service, this._auth) : super(const ProfileState());

  final ProfileService _service;
  final AuthCubit _auth;

  Future<void> ensureLoaded() async {
    if (state.status == ProfileStatus.initial) await load();
  }

  /// Drops the cached profile back to the initial state — called on sign-out so
  /// the next user doesn't briefly see the previous account's data.
  void reset() => safeEmit(const ProfileState());

  Future<void> load() async {
    // Paint from the session user when we have one; only fall back to the
    // loading shimmer when there is genuinely nothing to show (first launch of
    // a fresh install, or a session still resolving).
    final seed = _auth.state.user;
    final hasContent = state.profile != null || seed != null;
    emit(
      hasContent
          ? state.copyWith(
              status: ProfileStatus.success,
              profile: state.profile ?? StudentModel.fromAuthUser(seed!),
              isSeeded: state.profile == null,
              isRefreshing: true,
            )
          : state.copyWith(status: ProfileStatus.loading, isRefreshing: true),
    );

    // Both calls go out together, but the header is released the moment the
    // *profile* lands — it doesn't render preferences, so waiting on them was
    // pure added latency.
    final profileFuture = _service.fetchProfile();
    final preferencesFuture = _service.fetchPreferences();

    // Preferences fold in whenever they arrive, and a failure is non-fatal:
    // the profile is what this screen is for.
    unawaited(
      preferencesFuture.then((result) {
        final preferences = result.dataOrNull;
        if (preferences != null) {
          safeEmit(state.copyWith(preferences: preferences));
        }
      }),
    );

    final profileResult = await profileFuture;
    safeEmit(
      profileResult.when(
        success: (profile) => state.copyWith(
          status: ProfileStatus.success,
          profile: profile,
          isSeeded: false,
          isRefreshing: false,
        ),
        // A refresh failing behind content the user can already see must not
        // replace it with an error — the seeded profile stays, and the next
        // pull-to-refresh tries again.
        failure: (failure) => state.profile != null
            ? state.copyWith(isRefreshing: false)
            : state.copyWith(
                status: ProfileStatus.failure,
                failure: failure,
                isRefreshing: false,
              ),
      ),
    );
  }

  /// Applies an edited profile. Returns the [Failure] on error, or null on
  /// success (so the caller can show a snackbar / pop).
  Future<Failure?> updateProfile({String? phoneNumber, String? bio}) async {
    final result = await _service.updateProfile(
      phoneNumber: phoneNumber,
      bio: bio,
    );
    return result.when(
      success: (profile) {
        safeEmit(state.copyWith(profile: profile));
        return null;
      },
      failure: (failure) => failure,
    );
  }

  /// Saves preferred category ids. Returns the [Failure] on error, or null on
  /// success.
  Future<Failure?> savePreferences(List<int> categoryIds) async {
    final result = await _service.updatePreferences(categoryIds);
    return result.when(
      success: (saved) {
        safeEmit(state.copyWith(preferences: saved));
        return null;
      },
      failure: (failure) => failure,
    );
  }
}
