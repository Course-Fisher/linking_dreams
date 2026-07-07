part of 'announcements_cubit.dart';

enum AnnouncementsStatus { loading, success, failure }

class AnnouncementsState {
  const AnnouncementsState({
    this.status = AnnouncementsStatus.loading,
    this.announcements = const [],
    this.failure,
  });

  final AnnouncementsStatus status;
  final List<AnnouncementModel> announcements;
  final Failure? failure;
}
