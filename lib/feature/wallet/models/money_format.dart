/// Renders one of the API's decimal-string amounts (`"1125.00"`) the way the
/// rest of the app writes money: whole rupees, `Rs.` prefixed.
///
/// Lives beside the models because that's where these strings come from — the
/// order, the refund and every screen that shows either need the same rendering
/// of the same field.
///
/// A zero amount reads as "Free" — a Rs. 0 order is a free enrolment, not a
/// payment of nothing. An unparseable amount is passed through rather than
/// swallowed, so a surprise from the server is visible instead of silent.
String rupees(String? amount) {
  final value = double.tryParse(amount ?? '');
  if (value == null) return 'Rs. ${amount ?? '—'}';
  if (value == 0) return 'Free';
  return 'Rs. ${value.toStringAsFixed(0)}';
}
