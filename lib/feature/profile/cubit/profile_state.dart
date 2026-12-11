part of 'profile_cubit.dart';

enum ProfileStatus { initial, loading, success, failure }

class ProfileState {
  const ProfileState({
    this.status = ProfileStatus.initial,
    this.profile,
    this.preferences = const [],
    this.failure,
    this.isRefreshing = false,
    this.isSeeded = false,
    this.options,
  });

  final ProfileStatus status;
  final StudentModel? profile;
  final List<int> preferences;
  final Failure? failure;

  /// A network refresh is in flight behind content that's already on screen.
  /// Used to keep the header visible instead of collapsing back to a shimmer.
  final bool isRefreshing;

  /// [profile] came from the cached session user rather than `GET /students/me`
  /// — real data, just possibly a few seconds stale.
  final bool isSeeded;

  /// Dropdown lists for the profile form; null until first fetched.
  final ProfileOptions? options;

  ProfileState copyWith({
    ProfileStatus? status,
    StudentModel? profile,
    List<int>? preferences,
    Failure? failure,
    bool? isRefreshing,
    bool? isSeeded,
    ProfileOptions? options,
  }) {
    return ProfileState(
      status: status ?? this.status,
      profile: profile ?? this.profile,
      preferences: preferences ?? this.preferences,
      failure: failure ?? this.failure,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isSeeded: isSeeded ?? this.isSeeded,
      options: options ?? this.options,
    );
  }
}
