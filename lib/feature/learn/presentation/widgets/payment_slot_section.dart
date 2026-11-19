import 'package:flutter/material.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../../home/models/index.dart';
import '../../../home/presentation/widgets/module_slot_card.dart';
import '../../../webview/presentation/screens/video_player_screen.dart';

/// The body of a `type: "payment"` module — a paywall, drawn as a checkout
/// step rather than as another promo card.
///
/// A payment card carries no price of its own: it says *that* the way on costs
/// money, and the course's installment ladder says *what*. So the section
/// leads with the module's own pitch, then states the exact thing being bought
/// — which installment, how many classes, how much — and ends in one button.
///
/// [bundle] is the next installment still for sale. Null means there's nothing
/// left to buy, and the section flips to saying so instead of showing a price
/// that can't be paid.
class PaymentSlotSection extends StatelessWidget {
  const PaymentSlotSection({
    super.key,
    required this.module,
    required this.bundle,
    required this.onPay,
    this.isBusy = false,
    this.inReview = false,
    this.hasLockedClasses = false,
  });

  final CourseModuleModel module;
  final CourseBundleModel? bundle;

  /// Opens the checkout sheet. Null when there is nothing to sell — the CTA
  /// goes with it rather than sitting there flat.
  final VoidCallback? onPay;

  /// A checkout is already in flight (gateway opening, status verifying), so
  /// the button holds rather than starting a second one.
  final bool isBusy;

  /// The next installment's payment proof is already with an admin — show
  /// that instead of asking for the money again.
  final bool inReview;

  /// Whether any class is still shut. Only consulted once everything is paid
  /// for, to tell "you're done" apart from "access hasn't landed yet".
  final bool hasLockedClasses;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final data = module.offerData;
    final description = module.description?.trim();
    final target = bundle;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (data != null && (data.hasVideo || data.hasImage)) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(AppConstants.radius + 4),
            // Video wins over artwork, same as every other card — a paywall
            // that came with a pitch video should play it.
            child: data.hasVideo
                ? VideoThumbnail(url: data.videoUrl!, title: module.title)
                : AspectRatio(
                    aspectRatio: 16 / 9,
                    child: AdaptiveImage(
                      imageUrl: data.image!,
                      fit: BoxFit.cover,
                    ),
                  ),
          ),
          const SizedBox(height: AppConstants.spacingMd),
        ],
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(ModuleType.payment.icon, size: 13, color: colors.primary),
            const SizedBox(width: 5),
            Text(
              ModuleType.payment.badgeLabel,
              style: context.textTheme.labelSmall?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppConstants.spacingXs),
        Text(
          module.title,
          style: context.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            height: 1.25,
          ),
        ),
        if (description != null && description.isNotEmpty) ...[
          const SizedBox(height: AppConstants.spacingXs),
          Text(
            stripHtml(description),
            style: context.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.45,
            ),
          ),
        ],
        const SizedBox(height: AppConstants.spacingMd),
        if (inReview)
          const _InReviewPanel()
        else if (target == null)
          _PaidUpPanel(hasLockedClasses: hasLockedClasses)
        else ...[
          _PricePanel(bundle: target),
          const SizedBox(height: AppConstants.spacingMd),
          CustomButton(
            text: target.priceValue == 0
                ? 'Unlock for free'
                : 'Pay Rs. ${target.priceValue.toStringAsFixed(0)}',
            icon: const Icon(Icons.lock_open_rounded, size: 18),
            isLoading: isBusy,
            onPressed: isBusy ? null : onPay,
          ),
          const SizedBox(height: AppConstants.spacingSm),
          Text(
            // eSewa is switched off for now; restore
            // 'Pay with eSewa or by QR. …' when the gateway row comes back in
            // PaymentMethodSheet.
            'Pay by QR. Your classes unlock as soon as the payment clears.',
            textAlign: TextAlign.center,
            style: context.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

/// What's being bought, stated once: the installment, its size, its price.
class _PricePanel extends StatelessWidget {
  const _PricePanel({required this.bundle});

  final CourseBundleModel bundle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final count = bundle.moduleIds.length;
    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(AppConstants.radius + 4),
        border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  bundle.displayTitle,
                  style: context.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  count == 0
                      ? 'Unlocks the next classes'
                      : 'Unlocks $count class${count > 1 ? 'es' : ''}',
                  style: context.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppConstants.spacingSm),
          Text(
            bundle.priceValue == 0
                ? 'Free'
                : 'Rs. ${bundle.priceValue.toStringAsFixed(0)}',
            style: context.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: colors.primary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Proof is in and an admin is on it. Nothing to pay, nothing to press.
class _InReviewPanel extends StatelessWidget {
  const _InReviewPanel();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const tint = AppColors.ratingStar;
    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppConstants.radius + 4),
        border: Border.all(color: tint.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.hourglass_top_rounded, size: 22, color: tint),
          const SizedBox(width: AppConstants.spacingMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Your payment is in review',
                  style: context.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  "We'll notify you once an admin approves it and your "
                  'classes unlock.',
                  style: context.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Nothing left to sell. Either the student is genuinely done, or they've paid
/// and access hasn't propagated — worth telling apart, since only one of those
/// is worth waiting on.
class _PaidUpPanel extends StatelessWidget {
  const _PaidUpPanel({required this.hasLockedClasses});

  final bool hasLockedClasses;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final success = AppColors.successColor(context);
    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: success.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppConstants.radius + 4),
        border: Border.all(color: success.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.verified_rounded, size: 22, color: success),
          const SizedBox(width: AppConstants.spacingMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  hasLockedClasses ? 'Payment received' : "You're all paid up",
                  style: context.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  hasLockedClasses
                      ? 'Access can take a moment to land — pull to refresh if '
                            'a class is still shut.'
                      : 'Every class in this course is yours.',
                  style: context.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
