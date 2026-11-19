import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'customer_care_state.dart';

/// The contacts behind the customer-care button (`GET /customer-care`).
///
/// An app-wide lazy singleton: the button is on every screen, and they all ask
/// the same question. Nothing is fetched until the sheet first opens; after
/// that, opening it again inside [freshFor] costs no request, and a stale copy
/// is shown at once while it re-checks in the background. A re-check that
/// fails keeps the contacts already on screen — the sheet only shows an error
/// when it has nothing at all to show.
class CustomerCareCubit extends AppCubit<CustomerCareState> {
  CustomerCareCubit(this._service, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now,
      super(const CustomerCareState());

  final SupportService _service;
  final DateTime Function() _clock;

  /// How long a fetched list is trusted before the next open re-checks it, so
  /// an admin's edit reaches a running app without a restart.
  static const Duration freshFor = Duration(minutes: 10);

  DateTime? _fetchedAt;

  /// Loads unless a fresh copy is already held or a load is in flight.
  Future<void> ensureLoaded() async {
    if (state.isLoading) return;
    final fetchedAt = _fetchedAt;
    if (state.status == CustomerCareStatus.success &&
        fetchedAt != null &&
        _clock().difference(fetchedAt) < freshFor) {
      return;
    }
    await load();
  }

  /// Always fetches — the sheet's retry.
  Future<void> load() async {
    final hadContacts = state.status == CustomerCareStatus.success;
    // A refresh keeps the list on screen; only a first load shows a skeleton.
    safeEmit(state.copyWith(isLoading: true));
    if (!hadContacts) {
      safeEmit(
        const CustomerCareState(
          status: CustomerCareStatus.loading,
          isLoading: true,
        ),
      );
    }
    final result = await _service.fetchCustomerCare();
    if (isClosed) return;
    switch (result) {
      case Success(:final data):
        _fetchedAt = _clock();
        safeEmit(
          CustomerCareState(status: CustomerCareStatus.success, contacts: data),
        );
      case ResultFailure(:final failure):
        safeEmit(
          hadContacts
              ? state.copyWith(isLoading: false)
              : CustomerCareState(
                  status: CustomerCareStatus.failure,
                  failure: failure,
                ),
        );
    }
  }
}
