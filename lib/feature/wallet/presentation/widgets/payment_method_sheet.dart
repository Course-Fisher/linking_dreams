import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/index.dart';
import '../../cubit/index.dart';

enum _PaymentMethod { esewa, manual }

/// Bottom sheet opened by "Enroll now" for a paid course — lets the student
/// pick eSewa (instant, automatic) or manual/QR (pay externally, upload
/// proof, an admin reviews it) before checkout starts, plus an optional
/// coupon code applied to whichever method is chosen.
class PaymentMethodSheet extends StatefulWidget {
  const PaymentMethodSheet({
    super.key,
    required this.courseId,
    required this.courseTitle,
    required this.displayPrice,
    this.originalPrice,
    this.hasDiscount = false,
    this.discountPercent,
  });

  final int courseId;
  final String courseTitle;
  final double displayPrice;
  final double? originalPrice;
  final bool hasDiscount;
  final int? discountPercent;

  static Future<void> show(
    BuildContext context, {
    required int courseId,
    required String courseTitle,
    required double displayPrice,
    double? originalPrice,
    bool hasDiscount = false,
    int? discountPercent,
  }) {
    final checkoutCubit = context.read<CheckoutCubit>();
    final manualCubit = context.read<ManualCheckoutCubit>();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => MultiBlocProvider(
        providers: [
          BlocProvider<CheckoutCubit>.value(value: checkoutCubit),
          BlocProvider<ManualCheckoutCubit>.value(value: manualCubit),
        ],
        child: PaymentMethodSheet(
          courseId: courseId,
          courseTitle: courseTitle,
          displayPrice: displayPrice,
          originalPrice: originalPrice,
          hasDiscount: hasDiscount,
          discountPercent: discountPercent,
        ),
      ),
    );
  }

  @override
  State<PaymentMethodSheet> createState() => _PaymentMethodSheetState();
}

class _PaymentMethodSheetState extends State<PaymentMethodSheet> {
  _PaymentMethod _method = _PaymentMethod.esewa;
  late final TextEditingController _couponController = TextEditingController();

  @override
  void dispose() {
    _couponController.dispose();
    super.dispose();
  }

  void _continue() {
    final coupon = _couponController.text.trim();
    final couponCode = coupon.isEmpty ? null : coupon;
    final checkoutCubit = context.read<CheckoutCubit>();
    final manualCubit = context.read<ManualCheckoutCubit>();
    Navigator.of(context).pop();
    switch (_method) {
      case _PaymentMethod.esewa:
        checkoutCubit.startCheckout(
          widget.courseId,
          productName: widget.courseTitle,
          couponCode: couponCode,
        );
      case _PaymentMethod.manual:
        manualCubit.startCheckout(widget.courseId, couponCode: couponCode);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppConstants.spacingLg,
        AppConstants.spacingMd,
        AppConstants.spacingLg,
        AppConstants.spacingLg + bottomInset,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: colors.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: AppConstants.spacingMd),
          Text(
            'Checkout',
            style: context.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppConstants.spacingXs),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: AppConstants.spacingSm,
            runSpacing: 2,
            children: [
              Text(
                'Rs. ${widget.displayPrice.toStringAsFixed(0)}',
                style: context.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (widget.hasDiscount && widget.originalPrice != null) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    'Rs. ${widget.originalPrice!.toStringAsFixed(0)}',
                    style: context.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                ),
                if (widget.discountPercent != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      '${widget.discountPercent}% off',
                      style: context.textTheme.labelMedium?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ],
          ),
          const SizedBox(height: AppConstants.spacingLg),
          CustomTextField(
            controller: _couponController,
            labelText: 'Coupon code (optional)',
            hintText: 'e.g. WELCOME10',
          ),
          const SizedBox(height: AppConstants.spacingLg),
          Text(
            'Payment method',
            style: context.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          _MethodTile(
            selected: _method == _PaymentMethod.esewa,
            icon: Icons.account_balance_wallet_outlined,
            title: 'Pay with eSewa',
            subtitle: 'Instant — verified automatically',
            onTap: () => setState(() => _method = _PaymentMethod.esewa),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          _MethodTile(
            selected: _method == _PaymentMethod.manual,
            icon: Icons.qr_code_scanner_rounded,
            title: 'Manual transaction (pay via QR)',
            subtitle: 'Scan, upload proof — an admin reviews it shortly',
            onTap: () => setState(() => _method = _PaymentMethod.manual),
          ),
          const SizedBox(height: AppConstants.spacingLg),
          CustomButton(text: 'Continue', onPressed: _continue),
        ],
      ),
    );
  }
}

class _MethodTile extends StatelessWidget {
  const _MethodTile({
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: selected
          ? colors.primary.withValues(alpha: 0.08)
          : colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(AppConstants.radius + 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppConstants.radius + 4),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(AppConstants.spacingMd),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppConstants.radius + 4),
            border: Border.all(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 22,
                color: selected ? colors.primary : colors.onSurfaceVariant,
              ),
              const SizedBox(width: AppConstants.spacingMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: context.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: context.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppConstants.spacingSm),
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                size: 20,
                color: selected ? colors.primary : colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
