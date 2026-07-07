part of 'home_cubit.dart';

enum HomeStatus { initial, loading, success, failure }

class HomeState {
  const HomeState({this.status = HomeStatus.initial, this.data, this.failure});

  final HomeStatus status;
  final HomeData? data;
  final Failure? failure;

  bool get isLoading => status == HomeStatus.loading;

  HomeState copyWith({HomeStatus? status, HomeData? data, Failure? failure}) {
    return HomeState(
      status: status ?? this.status,
      data: data ?? this.data,
      failure: failure ?? this.failure,
    );
  }
}
