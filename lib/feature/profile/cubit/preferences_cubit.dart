import '../../../core/index.dart';
import '../../home/models/index.dart';
import '../../home/services/index.dart';

part 'preferences_state.dart';

/// Drives the Preferences editor: loads all categories to choose from and
/// tracks the current selection. Persisting is delegated to the shared
/// [ProfileCubit] (the single writer of `/students/me/preferences`).
class PreferencesCubit extends AppCubit<PreferencesState> {
  PreferencesCubit(this._homeService) : super(const PreferencesState());

  final HomeService _homeService;

  Future<void> load(List<int> initialSelection) async {
    emit(state.copyWith(status: PreferencesStatus.loading));
    final result = await _homeService.fetchCategories();
    safeEmit(
      result.when(
        success: (categories) => state.copyWith(
          status: PreferencesStatus.success,
          categories: categories,
          selected: initialSelection.toSet(),
        ),
        failure: (failure) => state.copyWith(
          status: PreferencesStatus.failure,
          failure: failure,
        ),
      ),
    );
  }

  void toggle(int categoryId) {
    final selected = {...state.selected};
    if (!selected.remove(categoryId)) selected.add(categoryId);
    safeEmit(state.copyWith(selected: selected));
  }
}
