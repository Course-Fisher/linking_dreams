import '../../home/models/index.dart';

/// The details the eSewa mobile SDK needs to launch a payment: a unique
/// reference, a human label and the amount to charge. Kept UI- and
/// SDK-agnostic so it can be built from a course, a wallet top-up, or a
/// server-created transaction.
class EsewaPaymentRequest {
  const EsewaPaymentRequest({
    required this.productId,
    required this.productName,
    required this.amount,
    this.callbackUrl,
  });

  /// A unique reference for this attempt (server transaction id / uuid when we
  /// have one, otherwise a locally generated fallback).
  final String productId;

  /// Shown on the eSewa sheet, e.g. the course title.
  final String productName;

  /// Amount to charge, in NPR.
  final double amount;

  /// Optional gateway callback URL (unused by the native sheet flow).
  final String? callbackUrl;

  /// Builds a request for enrolling in [course]. The reference embeds the
  /// course id plus a timestamp so retries don't collide.
  factory EsewaPaymentRequest.forCourse(CourseModel course) {
    return EsewaPaymentRequest(
      productId: 'COURSE-${course.id}-${DateTime.now().millisecondsSinceEpoch}',
      productName: course.title,
      amount: course.displayPrice ?? 0,
    );
  }
}
