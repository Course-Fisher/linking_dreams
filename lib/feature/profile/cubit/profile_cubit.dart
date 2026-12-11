import 'dart:async';
import 'dart:io';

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
  Future<Failure?> updateProfile({
    String? name,
    String? phoneNumber,
    String? whatsappNumber,
    String? bio,
    String? academic,
    String? occupation,
    DateTime? dateOfBirth,
    String? currentAddress,
    String? homeAddress,
  }) async {
    final result = await _service.updateProfile(
      name: name,
      phoneNumber: phoneNumber,
      whatsappNumber: whatsappNumber,
      bio: bio,
      academic: academic,
      occupation: occupation,
      dateOfBirth: dateOfBirth,
      currentAddress: currentAddress,
      homeAddress: homeAddress,
    );
    return result.when(
      success: (profile) {
        _applyProfile(profile);
        return null;
      },
      failure: (failure) => failure,
    );
  }

  /// The profile form's dropdown lists (`GET /students/me/options`). Fetched
  /// once and kept; a failure leaves them empty so the next call retries.
  Future<ProfileOptions?> loadOptions() async {
    if (state.options != null) return state.options;
    final result = await _service.fetchOptions();
    final options = result.dataOrNull;
    if (options != null) safeEmit(state.copyWith(options: options));
    return options;
  }

  /// Fetches `GET /students/me` fresh and folds it in. Returns null when the
  /// request fails (the caller decides whether that should block anything).
  Future<StudentModel?> refreshProfile() async {
    final result = await _service.fetchProfile();
    final profile = result.dataOrNull;
    if (profile != null) {
      safeEmit(
        state.copyWith(
          status: ProfileStatus.success,
          profile: profile,
          isSeeded: false,
        ),
      );
    }
    return profile;
  }

  /// The student chose not to pick interests now. Returns the [Failure] on
  /// error, or null on success.
  Future<Failure?> skipPreferences() async {
    final result = await _service.skipPreferences();
    return result.when(
      success: (_) {
        final profile = state.profile;
        if (profile != null) {
          safeEmit(
            state.copyWith(profile: profile.copyWith(needsInterests: false)),
          );
        }
        return null;
      },
      failure: (failure) => failure,
    );
  }

  /// Uploads a new profile photo. Returns the [Failure] on error, or null.
  Future<Failure?> uploadAvatar(File file) async {
    final result = await _service.uploadAvatar(file);
    return result.when(
      success: (profile) {
        _applyProfile(profile);
        return null;
      },
      failure: (failure) => failure,
    );
  }

  /// Folds a saved profile into this state *and* the session user, so the
  /// Home greeting and anything else painted from `AuthUser` picks up the new
  /// name/photo without waiting for the next `get-session`.
  void _applyProfile(StudentModel profile) {
    // A response that omits a field the student didn't touch must not blank
    // it: merge over what's already held.
    final current = state.profile;
    final merged = current == null
        ? profile
        : current.copyWith(
            name: profile.name.isEmpty ? null : profile.name,
            phoneNumber: profile.phoneNumber,
            bio: profile.bio,
            avatarUrl: profile.avatarUrl,
            whatsappNumber: profile.whatsappNumber,
            academic: profile.academic,
            occupation: profile.occupation,
            dateOfBirth: profile.dateOfBirth,
            currentAddress: profile.currentAddress,
            homeAddress: profile.homeAddress,
            phoneNumberVerified: profile.phoneNumberVerified,
            isProfileComplete: profile.isProfileComplete,
            // The server recomputes these on every save.
            missingFields: profile.missingFields,
          );
    safeEmit(state.copyWith(profile: merged));
    _auth.updateUser(
      name: merged.name,
      image: merged.avatarUrl,
      phoneNumber: merged.phoneNumber,
      bio: merged.bio,
    );
  }

  /// Saves preferred category ids. Returns the [Failure] on error, or null on
  /// success.
  Future<Failure?> savePreferences(List<int> categoryIds) async {
    final result = await _service.updatePreferences(categoryIds);
    return result.when(
      success: (saved) {
        final profile = state.profile;
        safeEmit(
          state.copyWith(
            preferences: saved,
            // Saving interests also clears the server's `needsInterests`.
            profile: profile?.copyWith(needsInterests: false),
          ),
        );
        return null;
      },
      failure: (failure) => failure,
    );
  }
}
