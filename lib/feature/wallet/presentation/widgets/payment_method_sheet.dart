import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../../../feature/home/models/index.dart';

enum _PaymentMethod { esewa, manual }

/// Purchase option: either full course or a specific installment bundle.
enum _PurchaseOption { full, bundle }

/// Bottom sheet opened by "Enroll now" for a paid course — lets the student
/// pick a purchase option (full course or individual installment bundles) and
/// payment method (eSewa or manual/QR), plus an optional coupon code.
class PaymentMethodSheet extends StatefulWidget {
  const PaymentMethodSheet({
    super.key,
    required this.courseId,
    required this.courseTitle,
    required this.displayPrice,
    this.originalPrice,
    this.hasDiscount = false,
    this.discountPercent,
    this.bundles = const [],
  });

  final int courseId;
  final String courseTitle;
  final double displayPrice;
  final double? originalPrice;
  final bool hasDiscount;
  final int? discountPercent;
  final List<CourseBundleModel> bundles;

  static Future<void> show(
    BuildContext context, {
    required int courseId,
    required String courseTitle,
    required double displayPrice,
    double? originalPrice,
    bool hasDiscount = false,
    int? discountPercent,
    List<CourseBundleModel> bundles = const [],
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
          bundles: bundles,
        ),
      ),
    );
  }

  @override
  State<PaymentMethodSheet> createState() => _PaymentMethodSheetState();
}

class _PaymentMethodSheetState extends State<PaymentMethodSheet> {
  late _PurchaseOption _purchaseOption;
  CourseBundleModel? _selectedBundle;
  _PaymentMethod _method = _PaymentMethod.esewa;
  late final TextEditingController _couponController = TextEditingController();

  @override
  void initState() {
    super.initState();
    // The course-detail CTA advertises "Enroll for free" whenever a Rs. 0
    // bundle exists, so open on that bundle — the sheet then delivers exactly
    // what the button promised, with the paid options one tap below it.
    final free = _firstFreeBundle();
    _selectedBundle = free;
    _purchaseOption = free == null
        ? _PurchaseOption.full
        : _PurchaseOption.bundle;
  }

  CourseBundleModel? _firstFreeBundle() {
    for (final bundle in widget.bundles) {
      if (bundle.priceValue == 0) return bundle;
    }
    return null;
  }

  /// What the student is actually committing to — the full course, or the
  /// selected bundle.
  double get _effectivePrice => _purchaseOption == _PurchaseOption.full
      ? widget.displayPrice
      : _selectedBundle!.priceValue;

  /// A Rs. 0 selection needs no gateway: the intent call enrols outright
  /// (`requiresPayment == false`), whichever provider it names.
  bool get _isFreeSelection => _effectivePrice == 0;

  @override
  void dispose() {
    _couponController.dispose();
    super.dispose();
  }

  void _continue() {
    final coupon = _couponController.text.trim();
    // A free selection hides the coupon field — don't smuggle along whatever
    // was typed before the option was switched.
    final couponCode = coupon.isEmpty || _isFreeSelection ? null : coupon;
    final checkoutCubit = context.read<CheckoutCubit>();
    final manualCubit = context.read<ManualCheckoutCubit>();
    Navigator.of(context).pop();

    final List<int>? bundleIds = _purchaseOption == _PurchaseOption.bundle
        ? [_selectedBundle!.id]
        : null;

    switch (_method) {
      case _PaymentMethod.esewa:
        checkoutCubit.startCheckout(
          widget.courseId,
          productName: widget.courseTitle,
          couponCode: couponCode,
          bundleIds: bundleIds,
        );
      case _PaymentMethod.manual:
        manualCubit.startCheckout(
          widget.courseId,
          couponCode: couponCode,
          bundleIds: bundleIds,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final hasBundles = widget.bundles.isNotEmpty;
    final isFullCourse = _purchaseOption == _PurchaseOption.full;
    final isFree = _isFreeSelection;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppConstants.spacingLg,
        AppConstants.spacingMd,
        AppConstants.spacingLg,
        AppConstants.spacingLg + bottomInset,
      ),
      child: SingleChildScrollView(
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
            const SizedBox(height: AppConstants.spacingSm),
            // Header tracks the selected option, so the total never
            // contradicts the highlighted card. The discount badge and struck
            // original belong to the full course only — bundles are priced
            // outright.
            _PriceDisplay(
              displayPrice: _effectivePrice,
              originalPrice: isFullCourse ? widget.originalPrice : null,
              hasDiscount: isFullCourse && widget.hasDiscount,
              discountPercent: isFullCourse ? widget.discountPercent : null,
            ),
            const SizedBox(height: AppConstants.spacingLg),

            if (hasBundles) ...[
              Text(
                'Purchase option',
                style: context.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppConstants.spacingSm),
              _PurchaseOptionCard(
                title: 'Full course',
                subtitle:
                    'All ${widget.bundles.length} installment${widget.bundles.length > 1 ? 's' : ''} included',
                price: widget.displayPrice,
                originalPrice: widget.originalPrice,
                isSelected: _purchaseOption == _PurchaseOption.full,
                onTap: () => setState(() {
                  _purchaseOption = _PurchaseOption.full;
                  _selectedBundle = null;
                }),
              ),
              const SizedBox(height: AppConstants.spacingSm),
              ...widget.bundles.map(
                (bundle) => Padding(
                  padding: const EdgeInsets.only(
                    bottom: AppConstants.spacingSm,
                  ),
                  child: _PurchaseOptionCard(
                    title: bundle.displayTitle,
                    subtitle:
                        '${bundle.moduleIds.length} module${bundle.moduleIds.length > 1 ? 's' : ''}',
                    price: bundle.priceValue,
                    isSelected:
                        _purchaseOption == _PurchaseOption.bundle &&
                        _selectedBundle?.id == bundle.id,
                    onTap: () => setState(() {
                      _purchaseOption = _PurchaseOption.bundle;
                      _selectedBundle = bundle;
                    }),
                  ),
                ),
              ),
              const SizedBox(height: AppConstants.spacingLg),
            ],

            // Nothing to pay for a Rs. 0 option — a gateway picker and a
            // coupon field would both be dead controls, so state the outcome
            // instead. They come back the moment a paid option is selected.
            if (isFree)
              _FreeNotice(bundleTitle: _selectedBundle?.displayTitle)
            else ...[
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
              CustomTextField(
                controller: _couponController,
                labelText: 'Coupon code (optional)',
                hintText: 'e.g. WELCOME10',
              ),
            ],
            const SizedBox(height: AppConstants.spacingLg),
            CustomButton(
              text: isFree ? 'Start a free trial' : 'Continue',
              onPressed: _continue,
            ),
          ],
        ),
      ),
    );
  }
}

class _PriceDisplay extends StatelessWidget {
  const _PriceDisplay({
    required this.displayPrice,
    this.originalPrice,
    this.hasDiscount = false,
    this.discountPercent,
  });

  final double displayPrice;
  final double? originalPrice;
  final bool hasDiscount;
  final int? discountPercent;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: AppConstants.spacingSm,
      runSpacing: 2,
      children: [
        Text(
          'Rs. ${displayPrice.toStringAsFixed(0)}',
          style: context.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        if (hasDiscount && originalPrice != null) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Text(
              'Rs. ${originalPrice!.toStringAsFixed(0)}',
              style: context.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
                decoration: TextDecoration.lineThrough,
              ),
            ),
          ),
          if (discountPercent != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppConstants.spacingSm,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppConstants.radius),
                ),
                child: Text(
                  '$discountPercent% off',
                  style: context.textTheme.labelSmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

/// Stands in for the payment-method picker when the selected option is Rs. 0 —
/// there's no gateway round-trip, the intent call enrols on the spot.
class _FreeNotice extends StatelessWidget {
  const _FreeNotice({this.bundleTitle});

  final String? bundleTitle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppConstants.radius + 4),
        border: Border.all(color: colors.primary.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.check_circle_outline_rounded,
            size: 22,
            color: colors.primary,
          ),
          const SizedBox(width: AppConstants.spacingMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No payment needed',
                  style: context.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  bundleTitle == null
                      ? "You'll be enrolled instantly"
                      : "You'll be enrolled in $bundleTitle instantly",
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

class _PurchaseOptionCard extends StatelessWidget {
  const _PurchaseOptionCard({
    required this.title,
    required this.subtitle,
    required this.price,
    this.originalPrice,
    required this.isSelected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final double price;
  final double? originalPrice;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: isSelected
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
              color: isSelected ? colors.primary : colors.outlineVariant,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                isSelected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                size: 22,
                color: isSelected ? colors.primary : colors.onSurfaceVariant,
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
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Rs. ${price.toStringAsFixed(0)}',
                    style: context.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: isSelected ? colors.primary : colors.onSurface,
                    ),
                  ),
                  if (originalPrice != null && originalPrice! > price)
                    Text(
                      'Rs. ${originalPrice!.toStringAsFixed(0)}',
                      style: context.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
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
