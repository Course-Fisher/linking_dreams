import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

// Theme barrel only (not `config/index.dart`) — the sheet needs `AppColors`,
// not the router/app graph the full barrel drags in.
import '../../../../config/theme/index.dart';
import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../../../feature/home/models/index.dart';

enum _PaymentMethod { esewa, manual }

/// Purchase option: either full course or a specific installment bundle.
enum _PurchaseOption { full, bundle }

/// Cards and grouped rows round one step softer than interactive controls.
/// Derived from the token so the app's single radius knob still governs it.
const double _cardRadius = AppConstants.radius + 4;

/// How long the payment step takes to fade/expand in or out.
const Duration _sectionSwapDuration = Duration(milliseconds: 240);

/// Bottom sheet opened by "Enroll now" for a paid course — lets the student
/// pick a purchase option (full course or individual installment bundles) and
/// payment method, plus an optional coupon code.
///
/// **eSewa is switched off for now** — the gateway row is commented out in
/// [_PaymentMethodList] and manual/QR is the only method offered. Everything
/// behind it (`CheckoutCubit`, `EsewaService`, the SDK, the `_PaymentMethod
/// .esewa` branch in `_continue`) is untouched, so turning it back on is
/// uncommenting that row and restoring the default below.
///
/// The two choices are deliberately drawn as *different* UI patterns so they
/// never read as one long list of look-alike radios: plans are standalone
/// cards (what you buy), payment methods are a single grouped list (how you
/// pay). A running total sits in a fixed footer above the CTA.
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

  /// The course's installment bundles. Ones the student already owns are shown
  /// as owned and can't be selected — see [_PlanCard].
  final List<CourseBundleModel> bundles;

  /// Whether "Full course" is on the menu. False when the sheet is opened from
  /// inside the player, where the student is already part-way in and what they
  /// need is the installment covering the class they just hit — re-buying the
  /// whole course isn't a thing they can do.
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
          allowFullCourse: allowFullCourse,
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
  // Manual/QR while eSewa is switched off — the default has to be a method
  // the student can actually see selected. Was `_PaymentMethod.esewa`.
  _PaymentMethod _method = _PaymentMethod.manual;
  late final TextEditingController _couponController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    // The course-detail CTA advertises "Enroll for free" whenever a Rs. 0
    // bundle exists, so open on that bundle — the sheet then delivers exactly
    // what the button promised, with the paid options one tap below it. With
    // no free option, land on the first thing that's actually for sale rather
    // than on a card the student already owns.
    final opening =
        _firstBuyable((b) => b.priceValue == 0) ??
        (_showFullCourseCard ? null : _firstBuyable((_) => true));
    _selectedBundle = opening;
    _purchaseOption = opening == null
        ? _PurchaseOption.full
        : _PurchaseOption.bundle;
  }

  /// The first bundle matching [test] that the student can buy right now —
  /// not owned, not in review, and not waiting on an earlier installment.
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

  /// Whether the synthetic "Full course" card is worth drawing. With a free
  /// trial plus exactly one paid bundle, that paid bundle *is* the purchase —
  /// a second card for the same thing is the "3–4 confusing options" the
  /// feedback was about.
  bool get _showFullCourseCard {
    if (!widget.allowFullCourse) return false;
    final hasTrial = widget.bundles.any((b) => b.isFreeTrial);
    final paid = widget.bundles.where((b) => !b.isFreeTrial).length;
    return !(hasTrial && paid == 1);
  }

  /// The plan card title for [bundle]: the trial is "Free trial", and the one
  /// paid bundle opposite it reads as the whole course.
  String _bundleTitle(CourseBundleModel bundle) {
    if (bundle.isFreeTrial) return 'Free trial';
    if (!_showFullCourseCard && widget.allowFullCourse) return 'Full course';
    return bundle.displayTitle;
  }

  /// Whether there is anything left to buy. False only in the player-opened
  /// case where every installment is already owned — the CTA goes flat rather
  /// than starting a checkout for nothing.
  bool get _hasSelection =>
      _purchaseOption == _PurchaseOption.full || _selectedBundle != null;

  /// What the student is actually committing to — the full course, or the
  /// selected bundle.
  double get _effectivePrice => _purchaseOption == _PurchaseOption.full
      ? widget.displayPrice
      : _selectedBundle?.priceValue ?? 0;

  /// A Rs. 0 selection needs no gateway: the intent call enrols outright
  /// (`requiresPayment == false`), whichever provider it names.
  bool get _isFreeSelection => _effectivePrice == 0;

  /// What the bundles cost bought one by one — buying everything up front is
  /// usually cheaper, and the difference is worth showing rather than asking
  /// the student to add the installments up themselves.
  double? get _fullCourseSaving {
    // Only honest for a student buying from scratch: once some installments
    // are paid for, "the bundles add up to more" is comparing the full price
    // against money they've already spent.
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

  /// Applies a plan change and, when it turns a free selection into a paid one,
  /// scrolls the freshly revealed payment step into view — it mounts below the
  /// fold on a long plan list, and a checkout that silently grows a required
  /// step off-screen is how people end up staring at a "Continue" they don't
  /// trust.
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
      // Unreachable while the eSewa row is commented out of
      // [_PaymentMethodList], but kept so switching it back on is a one-line
      // change — and so the switch stays exhaustive over the enum.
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
    final keyboard = media.viewInsets.bottom;
    final hasBundles = widget.bundles.isNotEmpty;
    final isFullCourse = _purchaseOption == _PurchaseOption.full;
    // Nothing left to sell: every installment is already the student's and
    // there's no full-course option to fall back on. Nothing *selectable* is
    // not the same thing — an installment waiting on the one before it says
    // why on its own card, so that case gets no notice.
    final allOwned =
        !_hasSelection &&
        widget.bundles.every((b) => b.isOwned || b.isInReview);
    final isFree = _isFreeSelection && _hasSelection;
    // Header and footer stay put; only the choices scroll. The whole sheet
    // rides above the keyboard (the outer padding), so the coupon field being
    // typed into stays in view — the focused field scrolls itself on screen
    // once the sheet has room above the keyboard.
    final maxHeight = (media.size.height * 0.9) - keyboard;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: maxHeight.clamp(200, double.infinity),
        ),
        child: Column(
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
                            for (final (i, bundle)
                                in widget.bundles.indexed) ...[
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
                                  const SizedBox(
                                    height: AppConstants.spacingMd,
                                  ),
                                  _PaymentMethodList(
                                    selected: _method,
                                    onChanged: (method) =>
                                        setState(() => _method = method),
                                  ),
                                  const SizedBox(
                                    height: AppConstants.spacingMd,
                                  ),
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
              // The keyboard is already cleared by the outer padding; this is
              // just the gesture bar (zero while the keyboard covers it).
              bottomInset: media.padding.bottom,
              onContinue: _hasSelection ? _continue : null,
            ),
          ],
        ),
      ),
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
          // The framework draws the drag handle (theme sets
          // `showDragHandle: true`); a second one here read as two.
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

/// Numbered section heading. The step chip only appears when there is more
/// than one decision to make (i.e. the course has bundles).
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

/// A purchase option drawn as a standalone card: leading radio, name + what it
/// contains, price on the right. Deliberately chunkier than the payment rows
/// below it — this is the "what am I buying" decision.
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

  /// Positive badges (a free trial) read in the success colour; neutral ones
  /// (a saving on the full course) stay on brand pink.
  final bool badgeIsPositive;

  /// Already bought. The card stays on the list — the student should be able
  /// to see where their access already reaches — but it stops behaving like an
  /// option: no tap, no radio, a tick and muted copy instead.
  final bool isOwned;

  /// Proof is uploaded and with an admin — not owned yet, but not for sale
  /// again either.
  final bool isInReview;

  /// Set when the installment can't be bought yet (an earlier one comes
  /// first): the card is disabled and this replaces the subtitle.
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

/// The gateways as one grouped, hairline-divided list — a different shape from
/// the plan cards above, so "how you pay" never reads as another plan.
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
          // eSewa is switched off for now — uncomment this row (and the
          // divider) to bring the gateway back; nothing else has to change.
          // _MethodRow(
          //   selected: selected == _PaymentMethod.esewa,
          //   icon: Icons.account_balance_wallet_rounded,
          //   title: 'Pay with eSewa',
          //   subtitle: 'Instant — verified automatically',
          //   onTap: () => onChanged(_PaymentMethod.esewa),
          // ),
          // Divider(height: 1, thickness: 1, color: colors.outlineVariant),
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
              // Logo-style tile: the payment rows lead with a filled badge
              // where the plans lead with a radio.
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
              // Check-on-selection only — no empty circles, so the list stays
              // visually quieter than the plan radios above.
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

/// Stands in for the payment step when the selected plan is Rs. 0 — there's no
/// gateway round-trip, the intent call enrols on the spot.
/// Shown when the sheet has nothing to sell — every installment is owned.
/// Only reachable from the player, where "Full course" isn't an option; the
/// CTA below it is flat, so this is the sheet's whole answer.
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

/// Pinned summary + CTA. Keeping the total next to the button (rather than at
/// the top of the sheet) means the amount is always in view, however far the
/// plan list scrolls.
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

  /// Null when every option is already owned — the CTA goes flat rather than
  /// starting a checkout with nothing in it.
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
