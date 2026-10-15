import '../../../core/error/failure.dart';

/// What a `409` from `POST /enrollments/intent` actually meant.
///
/// The status code alone is ambiguous — the backend returns it both for "you
/// have an unfinished order" and for "you already own this" — and the body
/// carries no transaction id to tell them apart. `docs/payment_api.md` settles
/// it with a second call: if `/transactions/my?status=pending` has a row for
/// the course, the student dropped off mid-payment and the order is resumable;
/// if it has none, they are already enrolled.
///
/// The third case matters as much as the other two: when that lookup itself
/// fails we know *nothing* new, so the original `409` must surface as the
/// error it was rather than be reported as either outcome.
enum EnrollmentConflict {
  /// A pending order was found and a fresh payment attempt opened on it.
  resumed,

  /// No pending order — the conflict is an enrollment the student already has.
  noPendingOrder,

  /// The pending-order lookup failed; the conflict stays uninterpreted.
  lookupFailed,
}

/// A `409` from `POST /enrollments/intent` that is about installment order,
/// not about an existing order or enrollment: "Pay the earlier installment
/// first", or "This installment opens after the classes of the earlier
/// installment finish". Neither has a pending order to resume nor means the
/// student is enrolled, so the pending-order lookup is skipped and the
/// server's `message` is shown as it is.
bool isInstallmentOrderConflict(Failure failure) =>
    failure is ServerFailure &&
    failure.statusCode == 409 &&
    failure.message.toLowerCase().contains('earlier installment');
