part of 'preferences_cubit.dart';

enum PreferencesStatus { loading, success, failure }

class PreferencesState {
  const PreferencesState({
    this.status = PreferencesStatus.loading,
    this.categories = const [],
    this.selected = const {},
    this.failure,
  });

  final PreferencesStatus status;
  final List<CategoryModel> categories;
  final Set<int> selected;
  final Failure? failure;

  PreferencesState copyWith({
    PreferencesStatus? status,
    List<CategoryModel>? categories,
    Set<int>? selected,
    Failure? failure,
  }) {
    return PreferencesState(
      status: status ?? this.status,
      categories: categories ?? this.categories,
      selected: selected ?? this.selected,
      failure: failure ?? this.failure,
    );
  }
}
