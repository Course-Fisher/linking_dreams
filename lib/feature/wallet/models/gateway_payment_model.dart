/// The ready-to-submit gateway form returned by `POST /enrollments/intent`
/// (and by `POST /payments/:provider/initiate` on retries). The backend signs
/// it — the client must submit it verbatim, never rebuild it.
class GatewayPaymentModel {
  const GatewayPaymentModel({
    required this.provider,
    required this.method,
    required this.url,
    required this.fields,
  });

  /// Gateway id, e.g. `esewa` — the `:provider` URL segment for later calls.
  final String provider;

  /// HTTP method for the form submit (always `POST` today).
  final String method;

  /// The gateway's hosted-checkout endpoint the form posts to.
  final String url;

  /// Signed form fields, submitted as-is (one hidden input per entry).
  final Map<String, String> fields;

  /// This attempt's `transaction_uuid` — the `:providerRef` for the
  /// authoritative status poll. Save it before opening the gateway.
  String? get providerRef => fields['transaction_uuid'];

  factory GatewayPaymentModel.fromJson(Map<String, dynamic> json) {
    return GatewayPaymentModel(
      provider: json['provider'] as String? ?? 'esewa',
      method: json['method'] as String? ?? 'POST',
      url: json['url'] as String? ?? '',
      fields: switch (json['fields']) {
        final Map<String, dynamic> fields => fields.map(
          (key, value) => MapEntry(key, '${value ?? ''}'),
        ),
        _ => const {},
      },
    );
  }
}
