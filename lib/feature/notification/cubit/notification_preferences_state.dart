part of 'notification_preferences_cubit.dart';

enum NotificationPreferencesStatus { initial, loading, success, failure }

class NotificationPreferencesState {
  const NotificationPreferencesState({
    this.status = NotificationPreferencesStatus.initial,
    this.preferences = const NotificationPreferences(),
    this.isSaving = false,
    this.failure,
    this.feedback,
    this.feedbackId = 0,
  });

  final NotificationPreferencesStatus status;
  final NotificationPreferences preferences;

  /// True while a PATCH is in flight — the switches stay interactive (the UI is
  /// optimistic), this just drives the header's saving hint.
  final bool isSaving;
  final Failure? failure;

  /// One-shot message for a failed save, gated by [feedbackId].
  final String? feedback;
  final int feedbackId;

  NotificationPreferencesState copyWith({
    NotificationPreferencesStatus? status,
    NotificationPreferences? preferences,
    bool? isSaving,
    Failure? failure,
  }) {
    return NotificationPreferencesState(
      status: status ?? this.status,
      preferences: preferences ?? this.preferences,
      isSaving: isSaving ?? this.isSaving,
      failure: failure ?? this.failure,
      feedback: feedback,
      feedbackId: feedbackId,
    );
  }

  NotificationPreferencesState withFeedback(String message) {
    return NotificationPreferencesState(
      status: status,
      preferences: preferences,
      isSaving: isSaving,
      failure: failure,
      feedback: message,
      feedbackId: feedbackId + 1,
    );
  }
}
