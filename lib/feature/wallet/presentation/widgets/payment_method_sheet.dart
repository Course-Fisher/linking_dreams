import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../config/theme/index.dart';
import '../../../../core/index.dart';
import '../../../../feature/home/models/index.dart';
import '../../../profile/presentation/widgets/phone_number_prompt.dart';
import '../../cubit/index.dart';

enum _PaymentMethod { esewa, manual }

enum _PurchaseOption { full, bundle }

const double _cardRadius = AppConstants.radius + 4;
const Duration _sectionSwapDuration = Duration(milliseconds: 240);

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
    this.allowFullCourse = true,
  });

  final int courseId;
  final String courseTitle;
  final double displayPrice;
  final double? originalPrice;
  final bool hasDiscount;
  final int? discountPercent;
  final List<CourseBundleModel> bundles;
  final bool allowFullCourse;

  static Future<void> show(
    BuildContext context, {
    required int courseId,
    required String courseTitle,
    required double displayPrice,
    double? originalPrice,
    bool hasDiscount = false,
    int? discountPercent,
    List<CourseBundleModel> bundles = const [],
    bool allowFullCourse = true,
  }) async {
    final checkoutCubit = context.read<CheckoutCubit>();
    final manualCubit = context.read<ManualCheckoutCubit>();
    // Every plan here — the free trial included — starts an enrollment, which
    // the server refuses without a phone number. Ask for it first.
    if (!await ensurePhoneNumber(context) || !context.mounted) return;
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
        child: KeyboardAwareSheet(
          child: PaymentMethodSheet(
            courseId: courseId,
            courseTitle: courseTitle,
            displayPrice: displayPrice,
            originalPrice: originalPrice,
            hasDiscount: hasDiscount,
            discountPercent: discountPercent,
            bundles: bundles,
            allowFullCourse: allowFullCourse,
          ),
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
  _PaymentMethod _method =
      Platform.isIOS ? _PaymentMethod.esewa : _PaymentMethod.manual;
  late final TextEditingController _couponController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    final opening =
        _firstBuyable((b) => b.priceValue == 0) ??
        (_showFullCourseCard ? null : _firstBuyable((_) => true));
    _selectedBundle = opening;
    _purchaseOption = opening == null
        ? _PurchaseOption.full
        : _PurchaseOption.bundle;
  }

  CourseBundleModel? _firstBuyable(bool Function(CourseBundleModel) test) {
    for (final bundle in widget.bundles) {
      if (!bundle.isOwned &&
          !bundle.isInReview &&
          !bundle.isPurchaseBlocked &&
          test(bundle)) {
        return bundle;
      }
    }
    return null;
  }

  List<CourseBundleModel> get _listedBundles => [
    for (final bundle in widget.bundles)
      if (!bundle.isHiddenUntilEarlierPaid) bundle,
  ];

  bool get _showFullCourseCard {
    if (!widget.allowFullCourse) return false;
    final hasTrial = widget.bundles.any((b) => b.isFreeTrial);
    final paid = widget.bundles.where((b) => !b.isFreeTrial).length;
    return !(hasTrial && paid == 1);
  }

  String _bundleTitle(CourseBundleModel bundle) {
    if (bundle.isFreeTrial) return 'Free trial';
    if (!_showFullCourseCard && widget.allowFullCourse) return 'Full course';
    return bundle.displayTitle;
  }

  bool get _hasSelection =>
      _purchaseOption == _PurchaseOption.full || _selectedBundle != null;

  double get _effectivePrice => _purchaseOption == _PurchaseOption.full
      ? widget.displayPrice
      : _selectedBundle?.priceValue ?? 0;

  bool get _isFreeSelection => _effectivePrice == 0;

  double? get _fullCourseSaving {
    if (widget.bundles.any((bundle) => bundle.isOwned)) return null;
    final piecemeal = widget.bundles.fold<double>(
      0,
      (sum, bundle) => sum + bundle.priceValue,
    );
    final saving = piecemeal - widget.displayPrice;
    return saving > 0 ? saving : null;
  }

  @override
  void dispose() {
    _couponController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _selectPlan(VoidCallback apply) {
    final wasFree = _isFreeSelection;
    setState(apply);
    if (!wasFree || _isFreeSelection) return;

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    // Let the section finish expanding first, otherwise we'd scroll to an
    // extent that's still growing.
    Future<void>.delayed(
      reduceMotion ? Duration.zero : _sectionSwapDuration,
      () {
        if (!mounted || !_scrollController.hasClients) return;
        final target = _scrollController.position.maxScrollExtent;
        if (reduceMotion) {
          _scrollController.jumpTo(target);
        } else {
          _scrollController.animateTo(
            target,
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
          );
        }
      },
    );
  }

  void _continue() {
    if (!_hasSelection) return;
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
    final media = MediaQuery.of(context);
    final hasBundles = widget.bundles.isNotEmpty;
    final isFullCourse = _purchaseOption == _PurchaseOption.full;
    final allOwned =
        !_hasSelection &&
        widget.bundles.every((b) => b.isOwned || b.isInReview);
    final isFree = _isFreeSelection && _hasSelection;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SheetHeader(courseTitle: widget.courseTitle),
        Flexible(
          child: SingleChildScrollView(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(
              AppConstants.spacingLg,
              AppConstants.spacingXs,
              AppConstants.spacingLg,
              AppConstants.spacingLg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hasBundles) ...[
                  FadeSlideIn(
                    child: _StepLabel(
                      step: 1,
                      title: widget.allowFullCourse
                          ? 'Choose your plan'
                          : 'Choose an installment',
                      caption: widget.allowFullCourse
                          ? 'Unlock everything at once, or pay by installment.'
                          : 'Pick the installment that covers the classes '
                                'you need.',
                    ),
                  ),
                  const SizedBox(height: AppConstants.spacingMd),
                  FadeSlideIn(
                    delay: const Duration(milliseconds: 70),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_showFullCourseCard)
                          _PlanCard(
                            title: 'Full course',
                            subtitle:
                                'All ${widget.bundles.length} installment${widget.bundles.length > 1 ? 's' : ''} included',
                            price: widget.displayPrice,
                            originalPrice: widget.originalPrice,
                            badge: _fullCourseSaving == null
                                ? null
                                : 'Save Rs. ${_fullCourseSaving!.toStringAsFixed(0)}',
                            isSelected: isFullCourse,
                            onTap: () => _selectPlan(() {
                              _purchaseOption = _PurchaseOption.full;
                              _selectedBundle = null;
                            }),
                          ),
                        for (final (i, bundle) in _listedBundles.indexed) ...[
                          if (i > 0 || _showFullCourseCard)
                            const SizedBox(height: AppConstants.spacingSm),
                          _PlanCard(
                            title: _bundleTitle(bundle),
                            subtitle:
                                '${bundle.moduleIds.length} class${bundle.moduleIds.length > 1 ? 'es' : ''}',
                            price: bundle.priceValue,
                            // An installment the student has already paid for
                            // is still worth listing — it's how they see
                            // where their access ends — but it isn't for
                            // sale, so it can't be selected. Same for one
                            // whose proof an admin is still checking.
                            isOwned: bundle.isOwned,
                            isInReview: bundle.isInReview,
                            // Installments go in order: a later one is shut
                            // until the earlier one is paid and its classes
                            // are done. "Full course" is never blocked.
                            blockedReason: bundle.lockedReasonText,
                            badge: bundle.isOwned
                                ? 'Owned'
                                : bundle.isInReview
                                ? 'In review'
                                : bundle.isFreeTrial
                                ? 'No payment'
                                : null,
                            badgeIsPositive: true,
                            isSelected:
                                _purchaseOption == _PurchaseOption.bundle &&
                                _selectedBundle?.id == bundle.id,
                            onTap: () => _selectPlan(() {
                              _purchaseOption = _PurchaseOption.bundle;
                              _selectedBundle = bundle;
                            }),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppConstants.spacingLg),
                ],

                // Nothing to pay for a Rs. 0 option — a gateway picker and a
                // coupon field would both be dead controls, so state the
                // outcome instead. They come back the moment a paid option
                // is selected.
                AnimatedSize(
                  duration: media.disableAnimations
                      ? Duration.zero
                      : _sectionSwapDuration,
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: AnimatedContentSwitcher(
                    child: allOwned
                        ? const _AllOwnedNotice(key: ValueKey('owned'))
                        : !_hasSelection
                        ? const SizedBox.shrink(key: ValueKey('none'))
                        : isFree
                        ? _FreeNotice(
                            key: const ValueKey('free'),
                            bundleTitle: _selectedBundle?.displayTitle,
                          )
                        : Column(
                            key: const ValueKey('paid'),
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _StepLabel(
                                step: hasBundles ? 2 : null,
                                title: 'How you\'ll pay',
                              ),
                              const SizedBox(height: AppConstants.spacingMd),
                              _PaymentMethodList(
                                selected: _method,
                                onChanged: (method) =>
                                    setState(() => _method = method),
                              ),
                              const SizedBox(height: AppConstants.spacingMd),
                              CustomTextField(
                                controller: _couponController,
                                labelText: 'Coupon code (optional)',
                                hintText: 'e.g. WELCOME10',
                              ),
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
        _CheckoutFooter(
          total: _effectivePrice,
          originalPrice: isFullCourse ? widget.originalPrice : null,
          hasDiscount: isFullCourse && widget.hasDiscount,
          discountPercent: isFullCourse ? widget.discountPercent : null,
          isFree: isFree,
          // Just the gesture bar — the keyboard is [KeyboardAwareSheet]'s.
          bottomInset: context.sheetBottomInset,
          onContinue: _hasSelection ? _continue : null,
        ),
      ],
    );
  }
}

// ─── Header ─────────────────────────────────────────────────────────────────

class _SheetHeader extends StatelessWidget {
  const _SheetHeader({required this.courseTitle});

  final String courseTitle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spacingLg,
        AppConstants.spacingMd,
        AppConstants.spacingSm,
        AppConstants.spacingMd,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Checkout',
                      style: context.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    // Which course this is for — the sheet can be opened from a
                    // scrolled-away CTA, so the item shouldn't be implicit.
                    Text(
                      courseTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
                iconSize: 22,
                color: colors.onSurfaceVariant,
                tooltip: 'Close',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepLabel extends StatelessWidget {
  const _StepLabel({this.step, required this.title, this.caption});

  final int? step;
  final String title;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (step != null) ...[
              Container(
                width: 20,
                height: 20,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.primary,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$step',
                  style: context.textTheme.labelSmall?.copyWith(
                    color: colors.onPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: AppConstants.spacingSm),
            ],
            Text(
              title,
              style: context.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        if (caption != null) ...[
          const SizedBox(height: 2),
          Padding(
            padding: EdgeInsets.only(
              left: step == null ? 0 : 20 + AppConstants.spacingSm,
            ),
            child: Text(
              caption!,
              style: context.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ─── Step 1: plans ──────────────────────────────────────────────────────────

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.title,
    required this.subtitle,
    required this.price,
    this.originalPrice,
    this.badge,
    this.badgeIsPositive = false,
    this.isOwned = false,
    this.isInReview = false,
    this.blockedReason,
    required this.isSelected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final double price;
  final double? originalPrice;
  final String? badge;

  final bool badgeIsPositive;

  final bool isOwned;

  final bool isInReview;

  final String? blockedReason;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final success = AppColors.successColor(context);
    final accent = isOwned
        ? success
        : isInReview
        ? AppColors.ratingStar
        : badgeIsPositive
        ? success
        : colors.primary;
    // Owned and in-review cards never read as selected, whatever the parent
    // thinks.
    final blocked = blockedReason != null;
    final locked = isOwned || isInReview || blocked;
    final selected = isSelected && !locked;
    final muted = colors.onSurfaceVariant;
    return Material(
      color: locked
          ? colors.onSurface.withValues(alpha: 0.03)
          : selected
          ? colors.primary.withValues(alpha: 0.06)
          : colors.surface,
      borderRadius: BorderRadius.circular(_cardRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(_cardRadius),
        onTap: locked ? null : onTap,
        child: Container(
          padding: const EdgeInsets.all(AppConstants.spacingMd),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(_cardRadius),
            border: Border.all(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                isOwned
                    ? Icons.check_circle_rounded
                    : isInReview
                    ? Icons.hourglass_top_rounded
                    : blocked
                    ? Icons.lock_outline_rounded
                    : selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                size: 22,
                color: isOwned
                    ? success
                    : isInReview
                    ? AppColors.ratingStar
                    : selected
                    ? colors.primary
                    : muted,
              ),
              const SizedBox(width: AppConstants.spacingMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: locked ? muted : colors.onSurface,
                            ),
                          ),
                        ),
                        if (badge != null) ...[
                          const SizedBox(width: AppConstants.spacingSm),
                          _Pill(label: badge!, color: accent),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      blockedReason ?? subtitle,
                      style: context.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: blocked ? FontWeight.w600 : null,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppConstants.spacingSm),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Rs. ${price.toStringAsFixed(0)}',
                    style: context.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: locked
                          ? muted
                          : selected
                          ? colors.primary
                          : colors.onSurface,
                      // A price that can't be paid again shouldn't read as one.
                      decoration: isOwned ? TextDecoration.lineThrough : null,
                      decorationColor: muted,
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

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingSm,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppConstants.radius),
      ),
      child: Text(
        label,
        style: context.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

// ─── Step 2: payment ────────────────────────────────────────────────────────

class _PaymentMethodList extends StatelessWidget {
  const _PaymentMethodList({required this.selected, required this.onChanged});

  final _PaymentMethod selected;
  final ValueChanged<_PaymentMethod> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_cardRadius),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        children: [
          if (Platform.isIOS)
            _MethodRow(
              selected: selected == _PaymentMethod.esewa,
              icon: Icons.account_balance_wallet_rounded,
              title: 'Pay with eSewa',
              subtitle: 'Fast, secure — confirmed instantly',
              onTap: () => onChanged(_PaymentMethod.esewa),
            )
          else
            _MethodRow(
              selected: selected == _PaymentMethod.manual,
              icon: Icons.qr_code_scanner_rounded,
              title: 'Manual transaction (pay via QR)',
              subtitle: 'Scan, upload proof — an admin reviews it shortly',
              onTap: () => onChanged(_PaymentMethod.manual),
            ),
        ],
      ),
    );
  }
}

class _MethodRow extends StatelessWidget {
  const _MethodRow({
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
      color: selected ? colors.primary.withValues(alpha: 0.06) : colors.surface,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppConstants.spacingMd),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected
                      ? colors.primary.withValues(alpha: 0.12)
                      : colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(AppConstants.radius),
                ),
                child: Icon(
                  icon,
                  size: 20,
                  color: selected ? colors.primary : colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: AppConstants.spacingMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: context.textTheme.bodyMedium?.copyWith(
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w600,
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
                selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                size: 20,
                color: selected ? colors.primary : colors.outlineVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AllOwnedNotice extends StatelessWidget {
  const _AllOwnedNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final success = AppColors.successColor(context);
    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: success.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(_cardRadius),
        border: Border.all(color: success.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.verified_rounded, size: 22, color: success),
          const SizedBox(width: AppConstants.spacingMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'You already own every installment',
                  style: context.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'If a class is still locked, pull to refresh the course — '
                  'access can take a moment to land.',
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

class _FreeNotice extends StatelessWidget {
  const _FreeNotice({super.key, this.bundleTitle});

  final String? bundleTitle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final success = AppColors.successColor(context);
    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: success.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(_cardRadius),
        border: Border.all(color: success.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.check_circle_rounded, size: 22, color: success),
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

// ─── Footer ─────────────────────────────────────────────────────────────────

class _CheckoutFooter extends StatelessWidget {
  const _CheckoutFooter({
    required this.total,
    required this.originalPrice,
    required this.hasDiscount,
    required this.discountPercent,
    required this.isFree,
    required this.bottomInset,
    required this.onContinue,
  });

  final double total;
  final double? originalPrice;
  final bool hasDiscount;
  final int? discountPercent;
  final bool isFree;
  final double bottomInset;

  final VoidCallback? onContinue;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final showStrike = hasDiscount && originalPrice != null;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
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
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  'Total',
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              if (showStrike) ...[
                Text(
                  'Rs. ${originalPrice!.toStringAsFixed(0)}',
                  style: context.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
                const SizedBox(width: AppConstants.spacingSm),
              ],
              Text(
                'Rs. ${total.toStringAsFixed(0)}',
                style: context.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: isFree
                      ? AppColors.successColor(context)
                      : colors.onSurface,
                ),
              ),
            ],
          ),
          if (showStrike && discountPercent != null) ...[
            const SizedBox(height: AppConstants.spacingXs),
            Align(
              alignment: Alignment.centerRight,
              child: _Pill(
                label: '$discountPercent% off applied',
                color: colors.primary,
              ),
            ),
          ],
          const SizedBox(height: AppConstants.spacingMd),
          CustomButton(
            text: isFree ? 'Start a free trial' : 'Continue',
            onPressed: onContinue,
          ),
        ],
      ),
    );
  }
}
