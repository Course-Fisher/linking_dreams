part of 'home_cubit.dart';

enum HomeStatus { initial, loading, success }

class HomeState {
  const HomeState({
    this.status = HomeStatus.initial,
    this.data,
    this.selectedCategoryId,
    this.isShowcaseLoading = false,
  });

  final HomeStatus status;
  final HomeData? data;

  /// The category chip the student picked, or null for "all". Lives here
  /// rather than in the view: the showcase is re-fetched for it, so the
  /// rails and the chip have to agree on what was asked for.
  final int? selectedCategoryId;

  /// A category change is in flight — the rails fade rather than vanish.
  final bool isShowcaseLoading;

  bool get isLoading => status == HomeStatus.loading;

  HomeState copyWith({
    HomeStatus? status,
    HomeData? data,
    int? Function()? selectedCategoryId,
    bool? isShowcaseLoading,
  }) {
    return HomeState(
      status: status ?? this.status,
      data: data ?? this.data,
      selectedCategoryId: selectedCategoryId != null
          ? selectedCategoryId()
          : this.selectedCategoryId,
      isShowcaseLoading: isShowcaseLoading ?? this.isShowcaseLoading,
    );
  }
}
