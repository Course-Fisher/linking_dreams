part of 'profile_cubit.dart';

enum ProfileStatus { initial, loading, success, failure }

class ProfileState {
  const ProfileState({
    this.status = ProfileStatus.initial,
    this.profile,
    this.preferences = const [],
    this.failure,
  });

  final ProfileStatus status;
  final StudentModel? profile;
  final List<int> preferences;
  final Failure? failure;

  ProfileState copyWith({
    ProfileStatus? status,
    StudentModel? profile,
    List<int>? preferences,
    Failure? failure,
  }) {
    return ProfileState(
      status: status ?? this.status,
      profile: profile ?? this.profile,
      preferences: preferences ?? this.preferences,
      failure: failure ?? this.failure,
    );
  }
}
