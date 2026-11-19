import 'dart:io';

import '../../../core/index.dart';
import '../models/index.dart';

/// Client legs of manual (QR) checkout — a second checkout path alongside
/// eSewa where the student pays a platform QR code out-of-band and an admin
/// approves it (no gateway round-trip, no push/webhook). The order itself is
/// created the same way as any other checkout, via
/// `PaymentService.createEnrollmentIntent(provider: 'manual')`; this service
/// covers the manual-only legs that follow.
abstract interface class ManualPaymentService {
  /// `GET /settings/payment-qr` — the single platform-wide QR image. Just
  /// needs to be signed in, no special permission.
  Future<Result<PaymentQrModel>> fetchPaymentQr();

  /// `POST /transactions/:id/payment-proof` — multipart upload of the payment
  /// screenshot plus the phone number it was paid from. Self-scoped to the
  /// caller's own transaction, and only while it's still `pending`. The
  /// transaction stays `pending` after this call — submitted ≠ approved.
  Future<Result<PaymentTransactionModel>> submitPaymentProof({
    required int transactionId,
    required File file,
    required String phoneNumber,
  });

  /// `GET /transactions/:id` — used to resume an in-progress manual checkout
  /// (e.g. the student already submitted proof before backgrounding the app),
  /// so the UI can skip straight to "under review" instead of re-showing the
  /// upload form.
  Future<Result<PaymentTransactionModel>> fetchTransaction(int transactionId);
}
