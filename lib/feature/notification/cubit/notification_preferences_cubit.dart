import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'notification_preferences_state.dart';

/// Drives the notification settings screen: `GET`/`PATCH
/// /notifications/preferences`.
///
/// Toggles are optimistic — the switch moves the instant it's tapped and rolls
/// back with a message if the server refuses — and each one PATCHes only the
/// field it changed, so two switches flipped in quick succession can't clobber
/// each other.
class NotificationPreferencesCubit
    extends AppCubit<NotificationPreferencesState> {
  NotificationPreferencesCubit(this._service)
    : super(const NotificationPreferencesState());

  final NotificationService _service;

  Future<void> load() async {
    emit(state.copyWith(status: NotificationPreferencesStatus.loading));
    final result = await _service.fetchPreferences();
    safeEmit(
      result.when(
        success: (preferences) => state.copyWith(
          status: NotificationPreferencesStatus.success,
          preferences: preferences,
        ),
        failure: (failure) => state.copyWith(
          status: NotificationPreferencesStatus.failure,
          failure: failure,
        ),
      ),
    );
  }

  /// The master switch. Turning it off blocks all push; the category switches
  /// stay as they were so flipping it back restores the user's choices.
  Future<void> setPushEnabled(bool value) {
    return _patch(
      optimistic: state.preferences.copyWith(pushEnabled: value),
      patch: NotificationPreferencesPatch(pushEnabled: value),
    );
  }

  Future<void> setCategory(NotificationPreferenceKey key, bool value) {
    return _patch(
      optimistic: state.preferences.withKey(key, value),
      patch: NotificationPreferencesPatch.key(key, value),
    );
  }

  Future<void> _patch({
    required NotificationPreferences optimistic,
    required NotificationPreferencesPatch patch,
  }) async {
    final previous = state.preferences;
    safeEmit(state.copyWith(preferences: optimistic, isSaving: true));

    final result = await _service.updatePreferences(patch);
    safeEmit(
      result.when(
        // Trust the server's echo over the optimistic copy — it's the full,
        // authoritative object after the merge.
        success: (saved) => state.copyWith(preferences: saved, isSaving: false),
        failure: (_) => state
            .copyWith(preferences: previous, isSaving: false)
            .withFeedback("Couldn't save your notification settings"),
      ),
    );
  }
}
