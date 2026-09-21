import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'advertisement_detail_state.dart';

/// Drives one ad's page: `GET /advertisements/:id`.
///
/// The detail endpoint returns exactly the same object as a list item, so when
/// the caller already has that object (it tapped a card) the screen renders
/// from the [seed] immediately and the fetch only confirms it. That makes the
/// page feel instant and keeps it usable if the request fails.
class AdvertisementDetailCubit extends AppCubit<AdvertisementDetailState> {
  AdvertisementDetailCubit(this._service)
    : super(const AdvertisementDetailState());

  final AdvertisementService _service;

  Future<void> load(int id, {AdvertisementModel? seed}) async {
    // Falls back to whatever is already on screen, so a pull-to-refresh can't
    // blank the page. The callers that refresh and retry pass no seed, and
    // without this the emit below wiped `ad` to null: the content flashed out
    // to a skeleton on every pull, and a refresh that then failed replaced a
    // perfectly good ad with a full-screen error.
    final existing = seed ?? state.ad;
    emit(
      AdvertisementDetailState(
        // Something to draw means this is a refresh, not a cold load.
        status: existing == null
            ? AdvertisementDetailStatus.loading
            : AdvertisementDetailStatus.success,
        ad: existing,
      ),
    );

    final result = await _service.fetchAdvertisement(id);
    safeEmit(
      result.when(
        success: (ad) => AdvertisementDetailState(
          status: AdvertisementDetailStatus.success,
          ad: ad,
        ),
        failure: (failure) {
          // Falling back to the seed matters most on a flaky connection: the
          // user tapped a card we already had, so showing an error instead of
          // the ad they just looked at would be a regression on nothing.
          final fallback = state.ad;
          if (fallback != null) {
            return AdvertisementDetailState(
              status: AdvertisementDetailStatus.success,
              ad: fallback,
            );
          }
          return AdvertisementDetailState(
            status: AdvertisementDetailStatus.failure,
            failure: failure,
          );
        },
      ),
    );
  }
}
