// ignore_for_file: public_member_api_docs, sort_constructors_first
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import '../../core/index.dart';
import '../../feature/support/presentation/widgets/customer_care_fab.dart';
import '../utils/constants/index.dart';

class BaseScaffoldWrapper<T> extends StatelessWidget {
  final Widget body;
  final double? hPadding;
  final double? bottompadding;
  final Color? backgroundColor;
  final PreferredSizeWidget? appBar;
  final Widget? floatingActionButton;
  final bool isScreenScrollable;
  final Widget? bottomSheet;
  final Widget? bottomNavigationBar;
  final List<Widget>? persistentButtons;
  final Future<void> Function()? onPullToRefresh;
  final void Function(bool, T?)? onPopInvokedWithResult;
  final bool? canPop;

  /// Tab screens hosted under the floating nav pill set this to true so their
  /// content extends to the screen's bottom edge and shows through around the
  /// pill. The screen's scrollable must then add
  /// `MediaQuery.paddingOf(context).bottom` to its own bottom padding so the
  /// last items can scroll clear of the pill. Leave false on pushed routes —
  /// they have no nav bar and need the bottom safe area (e.g. for CTAs).
  final bool extendBehindNavBar;

  const BaseScaffoldWrapper({
    super.key,
    required this.body,
    this.hPadding,
    this.bottompadding,
    this.backgroundColor,
    this.appBar,
    this.floatingActionButton,
    this.isScreenScrollable = false,
    this.bottomSheet,
    this.bottomNavigationBar,
    this.persistentButtons,
    this.onPullToRefresh,
    this.onPopInvokedWithResult,
    this.canPop,
    this.extendBehindNavBar = false,
  });

  @override
  Widget build(BuildContext context) {
    final bool isRoot = !context.canPop();
    final bool hasCustomBackHandler = onPopInvokedWithResult != null;
    final bool effectiveCanPop = canPop ?? (!isRoot && !hasCustomBackHandler);

    final scaffold = PopScope<T>(
      canPop: effectiveCanPop,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;

        final bottomInset = MediaQuery.maybeOf(context)?.viewInsets.bottom ?? 0;
        if (bottomInset > 0) {
          FocusManager.instance.primaryFocus?.unfocus();
          return;
        }

        if (hasCustomBackHandler) {
          onPopInvokedWithResult!.call(false, result);
          return;
        }

        if (isRoot) {
          // Nothing left to pop, so this press would close the app — ask
          // first, and let a second press within a couple of seconds through.
          ExitConfirmation.handleBack(context);
        }
      },
      child: Scaffold(
        persistentFooterButtons: persistentButtons,
        extendBody: true,
        resizeToAvoidBottomInset: true,
        backgroundColor: backgroundColor ?? context.colors.surface,
        appBar: appBar,
        bottomSheet: bottomSheet,
        bottomNavigationBar: bottomNavigationBar,
        floatingActionButton:
            floatingActionButton ??
            Padding(
              // Clear the floating nav pill: fixed pill clearance plus the
              // device's bottom safe-area inset (home indicator / gesture bar),
              // which varies per physical device — a fixed offset alone lets the
              // FAB touch the nav bar on devices with a taller inset.
              padding: EdgeInsets.only(
                bottom: 0 + MediaQuery.of(context).padding.bottom,
                right: 10,
              ),
              child: const CustomerCareFab(),
            ),
        body: SafeArea(
          bottom: !extendBehindNavBar,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: hPadding ?? AppSize.appSize16.w,
            ),
            child: body,
          ),
        ),
      ),
    );

    return onPullToRefresh != null
        ? RefreshIndicator(onRefresh: onPullToRefresh!, child: scaffold)
        : scaffold;
  }
}
