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
