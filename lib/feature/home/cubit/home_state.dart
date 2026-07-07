part of 'home_cubit.dart';

enum HomeStatus { initial, loading, success }

class HomeState {
  const HomeState({this.status = HomeStatus.initial, this.data});

  final HomeStatus status;
  final HomeData? data;

  bool get isLoading => status == HomeStatus.loading;

  HomeState copyWith({HomeStatus? status, HomeData? data}) {
    return HomeState(status: status ?? this.status, data: data ?? this.data);
  }
}
