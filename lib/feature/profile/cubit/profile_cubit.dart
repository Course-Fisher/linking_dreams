import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'profile_state.dart';

/// Owns the signed-in student's profile + learning preferences. Registered as a
/// singleton so the Profile tab, Edit Profile and Preferences screens all read
/// and mutate the same source of truth.
class ProfileCubit extends AppCubit<ProfileState> {
  ProfileCubit(this._service) : super(const ProfileState());

  final ProfileService _service;

  Future<void> ensureLoaded() async {
    if (state.status == ProfileStatus.initial) await load();
  }

  /// Drops the cached profile back to the initial state — called on sign-out so
  /// the next user doesn't briefly see the previous account's data.
  void reset() => safeEmit(const ProfileState());

  Future<void> load() async {
    emit(state.copyWith(status: ProfileStatus.loading));

    final profileFuture = _service.fetchProfile();
    final preferencesFuture = _service.fetchPreferences();
    final profileResult = await profileFuture;
    final preferencesResult = await preferencesFuture;

    safeEmit(
      profileResult.when(
        success: (profile) => state.copyWith(
          status: ProfileStatus.success,
          profile: profile,
          // Preferences failing shouldn't fail the whole profile.
          preferences: preferencesResult.dataOrNull ?? const [],
        ),
        failure: (failure) => state.copyWith(
          status: ProfileStatus.failure,
          failure: failure,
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
