part of 'refund_request_cubit.dart';

enum RefundRequestStatus { idle, submitting, success, failure }

class RefundRequestState {
  const RefundRequestState({
    this.status = RefundRequestStatus.idle,
    this.refund,
    this.failure,
  });

  final RefundRequestStatus status;

  /// The filed request, once the API has accepted it.
  final RefundModel? refund;

  final Failure? failure;

  bool get isSubmitting => status == RefundRequestStatus.submitting;

  /// The inline error for the reason field — set when the failure is about
  /// what was typed rather than about the network.
  String? get reasonError => failure?.errorFor('reason');

  RefundRequestState copyWith({
    RefundRequestStatus? status,
    RefundModel? refund,
    Failure? failure,
  }) {
    return RefundRequestState(
      status: status ?? this.status,
      refund: refund ?? this.refund,
      failure: failure ?? this.failure,
    );
  }
}
