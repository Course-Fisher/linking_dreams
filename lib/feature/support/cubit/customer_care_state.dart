part of 'customer_care_cubit.dart';

enum CustomerCareStatus { initial, loading, success, failure }

class CustomerCareState {
  const CustomerCareState({
    this.status = CustomerCareStatus.initial,
    this.contacts = const [],
    this.failure,
    this.isLoading = false,
  });

  final CustomerCareStatus status;

  /// In the server's order, which is the admin's display order.
  final List<CustomerCareContactModel> contacts;

  final Failure? failure;

  /// A request is in flight — the first load, or a background re-check of a
  /// list that is still being shown.
  final bool isLoading;

  CustomerCareState copyWith({bool? isLoading}) => CustomerCareState(
    status: status,
    contacts: contacts,
    failure: failure,
    isLoading: isLoading ?? this.isLoading,
  );
}
