/// The eSewa **Mobile SDK** payment config, returned inside `payment` by
/// `POST /enrollments/intent` and `POST /payments/esewa_sdk/initiate`.
///
/// ```jsonc
/// "payment": {
///   "kind": "sdk",
///   "provider": "esewa_sdk",
///   "config": { "environment", "clientId", "secretId",
///               "productId", "productName", "productPrice" }
/// }
/// ```
///
/// The backend owns **every** value here — credentials, the final
/// [productPrice] (list price minus any coupon) and the [productId] (this
/// attempt's `providerRef`). Feed them into the Flutter SDK untouched;
/// recomputing or reformatting any of them makes the server's verification fail.
/// See `docs/payment_mobile.md`.
class EsewaSdkPayment {
  const EsewaSdkPayment({
    required this.provider,
    required this.environment,
    required this.clientId,
    required this.secretId,
    required this.productId,
    required this.productName,
    required this.productPrice,
  });

  /// Always `esewa_sdk` on mobile — the `:provider` URL segment for the status
  /// poll and retries. A different product from web's `esewa` (ePay v2), with a
  /// separate transaction namespace: never mix their refs.
  final String provider;

  /// `test` or `live` — selects the SDK environment.
  final String environment;

  final String clientId;
  final String secretId;

  /// This attempt's reference — the `:providerRef` the status poll looks up by.
  final String productId;

  /// Label shown on the eSewa sheet.
  final String productName;

  /// The final payable amount as a string (list price minus coupon), computed
  /// server-side. Passed to the SDK **verbatim** — never rounded or recomputed.
  final String productPrice;

  /// The value the authoritative status poll looks the payment up by.
  String get providerRef => productId;

  factory EsewaSdkPayment.fromJson(Map<String, dynamic> json) {
    // The SDK fields live under `config`; tolerate a flattened body too.
    final config = json['config'] is Map<String, dynamic>
        ? json['config'] as Map<String, dynamic>
        : json;
    return EsewaSdkPayment(
      provider: json['provider'] as String? ?? 'esewa_sdk',
      environment: config['environment'] as String? ?? 'test',
      clientId: config['clientId'] as String? ?? '',
      secretId: config['secretId'] as String? ?? '',
      productId: config['productId'] as String? ?? '',
      productName: config['productName'] as String? ?? '',
      // Amount can arrive as a string or number — keep it as an exact string.
      productPrice: '${config['productPrice'] ?? ''}',
    );
  }
}
