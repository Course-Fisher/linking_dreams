part of 'advertisement_detail_cubit.dart';

enum AdvertisementDetailStatus { loading, success, failure }

class AdvertisementDetailState {
  const AdvertisementDetailState({
    this.status = AdvertisementDetailStatus.loading,
    this.ad,
    this.failure,
  });

  final AdvertisementDetailStatus status;
  final AdvertisementModel? ad;
  final Failure? failure;
}
