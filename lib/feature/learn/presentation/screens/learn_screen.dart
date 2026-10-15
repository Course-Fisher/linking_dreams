import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../../auth/cubit/index.dart';
import '../../../chat/services/index.dart';
import '../../../home/models/index.dart';
import '../../../home/presentation/widgets/module_slot_card.dart';
import '../../../notification/cubit/index.dart';
import '../../../wallet/index.dart';
import '../../../webview/presentation/screens/video_player_screen.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';
import '../widgets/index.dart';

/// The course player. `Live Classes` = the rich module player (video + Notes/
/// Resources/Assignments/Announcements + progress); `Course Content` = a
/// section→lesson video browser. Both share the pinned player; classes are
/// picked from the day tab strip, which is why there's no "Course content"
/// sheet button up here duplicating it.
class LearnScreen extends StatelessWidget {
  const LearnScreen({
    super.key,
    required this.courseId,
    this.courseTitle,
    this.initialModuleId,
  });

  final int courseId;
  final String? courseTitle;

  /// The live class to open on, when arriving from a notification deep link
  /// (`linkingdreams://module/88?courseId=12`). Ignored if the course doesn't
  /// contain it; otherwise the screen picks the first playable module.
  final int? initialModuleId;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<LearnCubit>(
          create: (_) => locator<LearnCubit>()
            ..load(
              courseId,
              courseTitle: courseTitle ?? '',
              initialModuleId: initialModuleId,
            ),
        ),
        BlocProvider<ModuleContentCubit>(
          create: (_) => locator<ModuleContentCubit>(),
        ),
        // A locked class is a class the student hasn't paid for yet, so the
        // player carries the same two checkout paths as the course detail
        // screen — eSewa and manual/QR — behind the hero's "Unlock" button.
        BlocProvider<CheckoutCubit>(create: (_) => locator<CheckoutCubit>()),
        BlocProvider<ManualCheckoutCubit>(
          create: (_) => locator<ManualCheckoutCubit>(),
        ),
      ],
      child: _LearnView(courseId: courseId, courseTitle: courseTitle),
    );
  }
}

/// Everything the learn screen's chrome needs from [LearnState]. A record so
/// [BlocSelector] can compare it by value and skip the rebuild when neither
/// half moved.
typedef _LearnChrome = ({String? title, CourseProgressModel? progress});

class _LearnView extends StatelessWidget {
  const _LearnView({required this.courseId, this.courseTitle});

  final int courseId;
  final String? courseTitle;

  /// Reacts to eSewa checkout transitions. A finished payment reloads the
  /// player rather than routing anywhere — the student is already inside the
  /// course, and what changed is which classes are theirs.
  void _onCheckoutChanged(BuildContext context, CheckoutState checkout) {
    switch (checkout.status) {
      case CheckoutStatus.enrolled:
      case CheckoutStatus.unlocked:
        context.read<LearnCubit>().retry();
        showSuccessCelebration(
          context,
          title: 'Payment successful 🎉',
          message: 'Your classes are unlocked and ready to go.',
          ctaLabel: 'Back to class',
        );
      case CheckoutStatus.paymentPending:
        showCustomSnackbar(
          context: context,
          messageTitle: checkout.message ?? 'Payment is still processing.',
          trailingLabel: 'Check again',
          onPressedTrailing: () =>
              context.read<CheckoutCubit>().confirmPayment(),
        );
      case CheckoutStatus.paymentFailed:
        showCustomSnackbar(
          context: context,
          messageTitle: checkout.message ?? 'Payment failed.',
          trailingLabel: 'Retry',
          onPressedTrailing: () => context.read<CheckoutCubit>().retryPayment(),
        );
      // Already paid for — the server knows, this screen didn't. Reload
      // rather than show a red error for something that isn't wrong.
      // Reload, and say what the server said rather than assume.
      case CheckoutStatus.alreadyEnrolled:
        context.read<LearnCubit>().retry();
        context.showSnackBar(
          checkout.failure?.displayMessage ??
              'This is already part of your enrollment.',
        );
      case CheckoutStatus.failure:
        context.showSnackBar(
          checkout.failure?.displayMessage ?? 'Something went wrong',
          isError: true,
        );
      // The native sheet opens on `awaitingGateway`; the rest are transient.
      case CheckoutStatus.awaitingGateway:
      case CheckoutStatus.idle:
      case CheckoutStatus.processing:
      case CheckoutStatus.verifying:
        break;
    }
  }

  /// Manual/QR checkout, mirroring the course-detail flow: `awaitingProof`
  /// opens the QR + upload sheet, `submitted` refreshes and says an admin will
  /// review it. The sheet stays open across both, so only the first opens it.
  void _onManualCheckoutChanged(
    BuildContext context,
    ManualCheckoutState checkout,
  ) {
    switch (checkout.status) {
      case ManualCheckoutStatus.awaitingProof:
        ManualPaymentSheet.show(context, context.read<ManualCheckoutCubit>());
      case ManualCheckoutStatus.submitted:
        context.read<LearnCubit>().retry();
        context.showSnackBar(
          'Payment proof submitted! An admin will review it shortly.',
        );
      case ManualCheckoutStatus.enrolled:
        context.read<LearnCubit>().retry();
        showSuccessCelebration(
          context,
          title: 'Payment successful 🎉',
          message: 'Your classes are unlocked and ready to go.',
          ctaLabel: 'Back to class',
        );
      case ManualCheckoutStatus.alreadyEnrolled:
        context.read<LearnCubit>().retry();
        context.showSnackBar(
          checkout.failure?.displayMessage ??
              'This is already part of your enrollment.',
        );
      case ManualCheckoutStatus.failure:
        context.showSnackBar(
          checkout.failure?.displayMessage ?? 'Something went wrong',
          isError: true,
        );
      case ManualCheckoutStatus.idle:
      case ManualCheckoutStatus.processing:
      case ManualCheckoutStatus.submittingProof:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<LearnCubit>();
    // Load the selected module's content on first success and whenever the
    // selected module changes.
    return MultiBlocListener(
      listeners: [
        BlocListener<LearnCubit, LearnState>(
          listenWhen: (p, c) =>
              c.status == LearnStatus.success &&
              (p.selectedModuleId != c.selectedModuleId ||
                  p.status != c.status),
          listener: (context, state) {
            final module = state.selectedModule;
            final content = context.read<ModuleContentCubit>();
            // No classes in this course (or none selected): there is nothing
            // to fetch, so hand the tabs an empty slot. Returning here instead
            // left the content cubit on `idle` and the sub-tabs shimmering for
            // a load that never starts.
            if (module == null) {
              content.clear();
              return;
            }
            // A locked class has no notes/resources/assignments/announcements
            // to give this student, and a slot card renders its own layout
            // instead of the sub-tabs — neither is worth five requests.
            if (module.isLocked || module.isSlot) {
              content.showEmpty(module.id, locked: module.isLocked);
            } else {
              content.load(module.id);
            }
          },
        ),
        BlocListener<CheckoutCubit, CheckoutState>(
          listener: _onCheckoutChanged,
        ),
        BlocListener<ManualCheckoutCubit, ManualCheckoutState>(
          listener: _onManualCheckoutChanged,
        ),
      ],
      // The chrome (app bar, progress strip, action pill) is driven by a
      // two-field projection, so the frequent emissions — picking a class,
      // recording a submission — rebuild the body alone and leave the shell
      // untouched.
      child: BlocSelector<LearnCubit, LearnState, _LearnChrome>(
        selector: (state) => (
          title: state.courseTitle.isNotEmpty ? state.courseTitle : courseTitle,
          // `displayProgress`, not the raw `progress`: the endpoint has been
          // seen reporting 0 for a cohort whose classes are already marked
          // completed in the same payload.
          progress: state.displayProgress,
        ),
        builder: (context, chrome) {
          return Scaffold(
            backgroundColor: context.colors.surface,
            appBar: _buildAppBar(context, chrome),
            floatingActionButton: _LearnActionsFab(
              courseId: courseId,
              courseTitle: chrome.title,
            ),
            body: BlocBuilder<LearnCubit, LearnState>(
              builder: (context, state) {
                return AnimatedContentSwitcher(
                  expand: true,
                  child: switch (state.status) {
                    LearnStatus.loading => const LearnSkeleton(
                      key: ValueKey('loading'),
                    ),
                    // Refresh is offered on the failure state only. The success
                    // state is a video player above a TabBarView, and a
                    // screen-wide vertical drag there would compete with both
                    // the player and the tabs' own scrollables — the "Course
                    // content" sheet is the way back to a fresh module list.
                    LearnStatus.failure => RefreshIndicator(
                      key: const ValueKey('failure'),
                      onRefresh: cubit.retry,
                      child: AppErrorView(
                        failure: state.failure!,
                        onRetry: cubit.retry,
                      ),
                    ),
                    LearnStatus.success => _LearnContent(
                      key: const ValueKey('success'),
                      state: state,
                    ),
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context, _LearnChrome chrome) {
    final progress = chrome.progress;
    return AppBar(
      backgroundColor: context.colors.surface,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded),
        onPressed: () => context.pop(),
      ),
      title: Text(
        chrome.title?.isNotEmpty == true ? chrome.title! : 'Course',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      // Discussions and Course chat now live in the floating action pill (see
      // `_LearnActionsFab`), within thumb reach while a class plays.
      bottom: (progress != null && progress.totalModules > 0)
          ? _ProgressStrip(progress: progress)
          : null,
    );
  }
}

/// The screen's two peer actions — Discussions and Course chat — docked
/// together as one floating pill instead of a pair of app-bar icons, so they
/// stay in thumb reach while a class plays.
///
/// One [Material] rather than two [FloatingActionButton]s: the pair reads as a
/// single control, and a lone widget sidesteps the duplicate-hero-tag clash two
/// FABs on one route would cause. Colour, corner shape and elevation come from
/// [FloatingActionButtonThemeData] so this still looks like the app's FAB.
///
/// Also owns the chat icon's unread badge (`GET /courses/:id/chat/unread`).
/// The count is re-read when a `chat_message` notification for this course
/// arrives, when the app comes back to the front, on coming back from the chat
/// itself, and on a slow poll — the server sends at most one chat notification
/// per course until it's read, so the second and third unread message would
/// otherwise never move the number.
class _LearnActionsFab extends StatefulWidget {
  const _LearnActionsFab({required this.courseId, required this.courseTitle});

  final int courseId;
  final String? courseTitle;

  static const double _side = 56;

  @override
  State<_LearnActionsFab> createState() => _LearnActionsFabState();
}

class _LearnActionsFabState extends State<_LearnActionsFab> {
  static const Duration _pollInterval = Duration(seconds: 30);

  int _unread = 0;

  /// True while a route pushed from here (chat, discussions) covers the
  /// player — nobody can see the badge, and the chat is marking itself read.
  bool _covered = false;

  StreamSubscription<int>? _chatSubscription;
  Timer? _pollTimer;
  late final AppLifecycleListener _lifecycle;

  int get courseId => widget.courseId;

  @override
  void initState() {
    super.initState();
    _chatSubscription = locator<NotificationCubit>().onChatMessage.listen((
      course,
    ) {
      if (course == courseId) _refreshUnread();
    });
    _pollTimer = Timer.periodic(_pollInterval, (_) => _refreshUnread());
    _lifecycle = AppLifecycleListener(onResume: _refreshUnread);
    _refreshUnread();
  }

  @override
  void dispose() {
    _chatSubscription?.cancel();
    _pollTimer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _refreshUnread() async {
    if (_covered || !locator<AuthCubit>().state.isAuthenticated) return;
    final result = await locator<ChatService>().unreadCount(courseId);
    // Covered since the request left: the chat has the thread open, so
    // whatever this says is already stale.
    if (!mounted || _covered) return;
    final count = result.dataOrNull;
    if (count != null && count != _unread) setState(() => _unread = count);
  }

  Future<void> _open(BuildContext context, String route) async {
    final isChat = route == AppRoutes.courseChat;
    _covered = true;
    // Opening the chat reads it — drop the badge now rather than when the
    // student comes back.
    if (isChat && _unread != 0) setState(() => _unread = 0);
    await context.pushNamed(
      route,
      pathParameters: {'courseId': '$courseId'},
      extra: widget.courseTitle,
    );
    _covered = false;
    if (!mounted) return;
    unawaited(_refreshUnread());
    // Marking the chat read clears its notification server-side; bring the
    // bell's count back in step.
    if (isChat) unawaited(locator<NotificationCubit>().reconcile());
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fab = Theme.of(context).floatingActionButtonTheme;
    final foreground = fab.foregroundColor ?? colors.onPrimary;
    return Padding(
      // Lifted clear of the screen's bottom edge — the default float sits low
      // enough to crowd the tab body's last row.
      padding: const EdgeInsets.only(bottom: AppConstants.spacingMd),
      child: Material(
        color: fab.backgroundColor ?? colors.primary,
        shape: fab.shape ?? const StadiumBorder(),
        elevation: fab.elevation ?? 0,
        clipBehavior: Clip.antiAlias,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _FabAction(
              icon: Icons.forum_outlined,
              tooltip: 'Discussions',
              color: foreground,
              onTap: () => _open(context, AppRoutes.courseForum),
            ),
            SizedBox(
              width: 1,
              height: AppConstants.spacingLg,
              child: ColoredBox(color: foreground.withValues(alpha: 0.24)),
            ),
            _FabAction(
              icon: Icons.chat_bubble_outline_rounded,
              tooltip: 'Course chat',
              color: foreground,
              badgeCount: _unread,
              onTap: () => _open(context, AppRoutes.courseChat),
            ),
          ],
        ),
      ),
    );
  }
}

/// One half of [_LearnActionsFab] — a square tap target the size of a standard
/// FAB, so each half is comfortably thumb-sized on its own.
class _FabAction extends StatelessWidget {
  const _FabAction({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
    this.badgeCount = 0,
  });

  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  /// Unread count drawn on the icon's corner. Nothing is drawn at zero.
  final int badgeCount;

  /// Counts above this render as "99+" so the badge can't outgrow the icon.
  static const int _maxBadgeCount = 99;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Tooltip(
      message: badgeCount > 0 ? '$tooltip, $badgeCount unread' : tooltip,
      child: InkWell(
        onTap: onTap,
        child: SizedBox.square(
          dimension: _LearnActionsFab._side,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(icon, size: 23, color: color),
              if (badgeCount > 0)
                Positioned(
                  top: 9,
                  right: 7,
                  child: Container(
                    constraints: const BoxConstraints(
                      minWidth: 18,
                      minHeight: 18,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      // The pill itself is the primary colour, so the badge
                      // inverts it to stay readable on top.
                      color: colors.onPrimary,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      badgeCount > _maxBadgeCount
                          ? '$_maxBadgeCount+'
                          : '$badgeCount',
                      style: context.textTheme.labelSmall?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w800,
                        height: 1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A premium labelled progress strip under the app bar: a caption row ("Your
/// progress" · "3 of 11 classes") over a rounded gradient bar, so the number
/// carries meaning instead of sitting bare next to a track.
class _ProgressStrip extends StatelessWidget implements PreferredSizeWidget {
  const _ProgressStrip({required this.progress});

  final CourseProgressModel progress;

  @override
  Size get preferredSize => const Size.fromHeight(50);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spacingMd,
        0,
        AppConstants.spacingMd,
        AppConstants.spacingSm + 2,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Your progress',
                style: context.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(width: AppConstants.spacingSm),
              // Expanded + ellipsis, not a Spacer: "11 of 11 classes · 100%"
              // needs 382pt of the 343pt a 375pt phone gives this row, and a
              // Spacer would push the count straight off the edge. The percent
              // lives in the bar below, so the count keeps the words.
              Expanded(
                child: Text(
                  '${progress.completedModules} of ${progress.totalModules} '
                  'classes',
                  maxLines: 1,
                  textAlign: TextAlign.right,
                  overflow: TextOverflow.ellipsis,
                  style: context.textTheme.labelSmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppConstants.spacingSm - 2),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppConstants.radius * 2),
            child: GradientProgressBar(value: progress.fraction, height: 6),
          ),
        ],
      ),
    );
  }
}

class _LearnContent extends StatelessWidget {
  const _LearnContent({super.key, required this.state});

  final LearnState state;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.showModeToggle)
          FadeSlideIn(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppConstants.spacingMd,
                AppConstants.spacingSm,
                AppConstants.spacingMd,
                AppConstants.spacingXs,
              ),
              child: _ModeToggle(mode: state.mode),
            ),
          ),
        // Offer / D1 / D2 … — slot cards keep their position in the feed and
        // get their own tab rather than a day slot.
        if (state.mode == LearnMode.liveClasses &&
            state.dayStripModules.length > 1)
          _DayTabs(
            modules: state.dayStripModules,
            selectedModuleId: state.selectedModuleId,
          ),
        if (state.isSlotSelected)
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppConstants.spacingMd),
              child: FadeSlideIn(
                // A `payment` card gets a checkout step of its own rather than
                // a promo card with a button on it — it's the one slot type
                // asking for money, and this screen already owns the flow.
                child: state.selectedModule!.isPaymentSlot
                    ? _PaymentSlot(state: state)
                    : ModuleSlotCard(
                        module: state.selectedModule!,
                        onRespond: (choiceId) =>
                            context.read<LearnCubit>().respondToOffer(
                              state.selectedModule!.id,
                              choiceId: choiceId,
                            ),
                      ),
              ),
            ),
          )
        else if (state.mode == LearnMode.liveClasses)
          // The player and the class card scroll away with the tab body rather
          // than pinning above it — dragging a long notes list is what a
          // student does here, and it should reclaim the whole screen. Only the
          // sub-tab bar stays put.
          Expanded(
            child: FadeSlideIn(
              delay: const Duration(milliseconds: 140),
              child: _LiveClassTabs(
                state: state,
                header: _LiveClassHeader(state: state),
              ),
            ),
          )
        else ...[
          if (state.selectedVideoUrl != null)
            LearnPlayer(
              videoUrl: state.selectedVideoUrl,
              placeholder: const SizedBox.shrink(),
            ),
          FadeSlideIn(
            delay: const Duration(milliseconds: 70),
            child: _ItemHeader(state: state),
          ),
          Expanded(
            child: FadeSlideIn(
              delay: const Duration(milliseconds: 140),
              child: _CourseContentBody(state: state),
            ),
          ),
        ],
      ],
    );
  }
}

/// Hosts [PaymentSlotSection] and keeps its button in step with whichever
/// checkout is running. Split out so the two `watch`es rebuild the paywall
/// alone rather than the whole player.
class _PaymentSlot extends StatelessWidget {
  const _PaymentSlot({required this.state});

  final LearnState state;

  @override
  Widget build(BuildContext context) {
    final bundle = state.nextPayableBundle;
    final busy =
        context.watch<CheckoutCubit>().state.isBusy ||
        context.watch<ManualCheckoutCubit>().state.isBusy;
    return PaymentSlotSection(
      module: state.selectedModule!,
      bundle: bundle,
      isBusy: busy,
      inReview: state.nextPaymentInReview != null,
      hasLockedClasses: state.hasLockedClasses,
      onPay: bundle == null ? null : () => _openUnlockSheet(context, state),
    );
  }
}

/// Height of one tab chip — shared by the [Tab] slot and the chip's own
/// background so the fill covers the slot exactly.
const double _chipHeight = 36;

/// Today's chip runs taller. The strip is a row of near-identical day pills,
/// and the one a student opens the app for is the one running today — size is
/// what makes it findable in peripheral vision, before any colour or glyph is
/// read. Kept to one step so the row still scans as a row.
const double _todayChipHeight = 42;

/// The height [module]'s chip is drawn at. Today's *open* class is the only one
/// promoted — the same rule the heartbeat follows, so the chip that pulses is
/// the chip that's bigger, rather than two different notions of "today"
/// landing on two different chips. A locked class on its own day stays the
/// normal size: it can't be opened, so growing it only makes the dead end
/// louder.
double _chipHeightFor(CourseModuleModel module) =>
    module.isOpenToday ? _todayChipHeight : _chipHeight;

/// How long a chip takes to pick up (or hand off) the selected colours. Matched
/// to the [TabBar]'s own indicator travel so the strip moves as one thing.
const Duration _chipFade = Duration(milliseconds: 200);

/// How strongly an unselected chip carries its status colour: the fill, then
/// the edge that outlines it. Both are one dial — raise them together and every
/// state (done, live, locked, slot card) deepens by the same amount, so no single
/// status starts shouting over the others.
const double _chipWash = 0.20;
const double _chipEdge = 0.42;

/// "D1 / D2 / …" tabs for the cohort's classes — the same day-per-module model
/// the course-detail curriculum uses, so the two screens read alike.
///
/// Selection lives on [LearnCubit], not the controller: tapping a tab tells the
/// cubit, and the controller follows whatever the state says (which also keeps
/// the tabs in step with the "Course content" sheet).
class _DayTabs extends StatefulWidget {
  const _DayTabs({required this.modules, required this.selectedModuleId});

  final List<CourseModuleModel> modules;
  final int? selectedModuleId;

  @override
  State<_DayTabs> createState() => _DayTabsState();
}

class _DayTabsState extends State<_DayTabs>
    with SingleTickerProviderStateMixin {
  late TabController _controller = _newController();

  /// Mirrors `_controller.index` so the tab *children* (whose icon colours flip
  /// with selection) rebuild when the selection moves — the indicator repaints
  /// itself, but the labels don't.
  late int _renderedIndex = _controller.index;

  TabController _newController() => TabController(
    length: widget.modules.length,
    vsync: this,
    initialIndex: _selectedIndex,
  )..addListener(_syncRenderedIndex);

  void _syncRenderedIndex() {
    if (mounted && _controller.index != _renderedIndex) {
      setState(() => _renderedIndex = _controller.index);
    }
  }

  int get _selectedIndex {
    final i = widget.modules.indexWhere((m) => m.id == widget.selectedModuleId);
    return i < 0 ? 0 : i;
  }

  @override
  void didUpdateWidget(covariant _DayTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.modules.length != widget.modules.length) {
      _controller.dispose();
      _controller = _newController();
      _renderedIndex = _controller.index;
    } else if (_controller.index != _selectedIndex) {
      // Selection changed elsewhere (the sheet, or the initial auto-pick).
      _controller.animateTo(_selectedIndex);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final labels = moduleTabLabels(widget.modules);
    return Container(
      padding: const EdgeInsets.only(
        top: AppConstants.spacingSm,
        bottom: AppConstants.spacingSm + 2,
      ),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: colors.outlineVariant, width: 0.5),
        ),
      ),
      child: TabBar(
        controller: _controller,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingMd - AppConstants.spacingXs,
        ),
        labelPadding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingXs,
        ),
        // No shared indicator: a single [TabBar] indicator can only draw one
        // shape, and slot chips are square while day chips are pills — so each
        // [_DayChip] paints its own selected fill instead.
        indicatorSize: TabBarIndicatorSize.label,
        indicator: const BoxDecoration(),
        labelColor: colors.onPrimary,
        unselectedLabelColor: colors.onSurfaceVariant,
        labelStyle: context.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w800,
        ),
        unselectedLabelStyle: context.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
        ),
        onTap: (i) =>
            context.read<LearnCubit>().selectModule(widget.modules[i].id),
        tabs: [
          for (final (i, module) in widget.modules.indexed)
            Tab(
              // Per-tab: the [TabBar] takes its height from the tallest tab
              // and centres the rest, so today's chip grows the strip a little
              // and every other chip keeps its own size inside it.
              height: _chipHeightFor(module),
              child: _DayChip(
                module: module,
                label: labels[i],
                selected: i == _renderedIndex,
              ),
            ),
        ],
      ),
    );
  }
}

/// One day / slot-card chip.
///
/// The strip carries two different things at once — which class is *open*, and
/// what state each class is *in* — so they're drawn with different weights.
/// Selection is the only solid fill on the row; status is a soft wash of its
/// own colour plus a small glyph. Filling every chip with its status colour
/// instead turns the strip into a row of signal lights, and leaves selection
/// with nothing louder to say.
class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.module,
    required this.label,
    required this.selected,
  });

  final CourseModuleModel module;
  final String label;
  final bool selected;

  /// The hue that stands for this class's state, and the glyph that names it.
  /// A class further out than today has neither — nothing has happened to it
  /// yet, and nothing is about to.
  (Color, IconData?) _status(BuildContext context) {
    final colors = context.colors;
    // Slot cards answer for themselves — each type brings its own glyph and
    // tint, so an announcement never reads as an offer on the strip.
    if (module.isSlot) return (module.type.tint(context), module.type.icon);
    if (module.isLive) return (colors.error, Icons.sensors_rounded);
    // The class the student is on (server's `isCurrent`) takes the brand hue
    // even when it isn't today, so the strip says which day they're up to. A
    // locked one keeps its padlock — the colour says "here", the glyph "shut".
    if (module.isCurrent) {
      return (
        colors.primary,
        module.isLocked
            ? Icons.lock_rounded
            : module.isToday
            ? Icons.today_rounded
            : Icons.my_location_rounded,
      );
    }
    if (module.isLocked) return (colors.onSurfaceVariant, Icons.lock_rounded);
    if (module.isCompleted) {
      return (AppColors.successColor(context), Icons.check_circle_rounded);
    }
    // Today's class. Worth finding in a strip of otherwise identical day
    // chips, so it takes the brand hue and the only date glyph on the row.
    if (module.isToday) return (colors.primary, Icons.today_rounded);
    return (colors.onSurfaceVariant, null);
  }

  /// Wraps [child] in the today heartbeat, and leaves every other state
  /// perfectly still — including a locked class on its own day, whose chip
  /// shows a padlock, and a blinking padlock invites a tap that goes nowhere.
  Widget _maybePulse(Widget child) =>
      module.isOpenToday && !module.isSlot ? SoftPulse(child: child) : child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isSlot = module.isSlot;
    final (tint, icon) = _status(context);
    final height = _chipHeightFor(module);
    // Two different things: the class the student should act on now (taller,
    // pulsing), and the class dated today whatever its state (ringed). A class
    // that already ran this morning is the second without being the first.
    final promoted = height != _chipHeight;
    // The current class wears the same brand ring as today's, so it reads as
    // highlighted when the selection has moved elsewhere.
    final today = (module.isToday || module.isCurrent) && !isSlot;

    // Selected chips are brand-filled; the rest wash their own status colour
    // over the surface — strong enough to read as a state at a glance, still
    // far short of the solid fill that means "open".
    final background = selected
        ? colors.primary
        : tint.withValues(alpha: _chipWash);
    final glyph = selected ? colors.onPrimary : tint;
    // The label stays high-contrast rather than taking the status hue — five
    // words in five colours is what made the strip hard to read.
    final foreground = selected ? colors.onPrimary : colors.onSurface;

    return AnimatedContainer(
      // Selection slides between chips, so its colour should travel with it
      // rather than snapping on at the destination.
      duration: _chipFade,
      curve: Curves.easeOut,
      height: height,
      // Squaring the circle: without a floor a plain "D1" would be narrower
      // than it is tall, so a day chip is at least as wide as it is high.
      constraints: isSlot ? null : BoxConstraints(minWidth: height),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(
          isSlot ? AppConstants.radius : height / 2,
        ),
        // Just enough edge to separate a chip from the strip behind it —
        // except today's, which takes a brand ring so it stays findable in a
        // strip of green ticks once the class has been marked completed.
        border: Border.all(
          color: selected
              ? Colors.transparent
              : today
              ? colors.primary.withValues(alpha: 0.55)
              : tint.withValues(alpha: _chipEdge),
          width: !selected && today ? 1.4 : 1,
        ),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: colors.primary.withValues(alpha: 0.26),
                  blurRadius: 8,
                  spreadRadius: -2,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      // Today's chip widens with its height — a taller pill on the same
      // padding reads as stretched rather than promoted.
      padding: EdgeInsets.symmetric(
        horizontal: promoted
            ? AppConstants.spacingSm + AppConstants.spacingXs
            : AppConstants.spacingSm,
      ),
      alignment: Alignment.center,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            // Travels with the fill — a glyph that flipped to white instantly
            // over a still-pink-ing chip is the flicker this avoids. Today's
            // glyph also pulses, so the right tab is findable without reading
            // the strip; a pulsing chip *body* would strobe the whole header.
            _maybePulse(
              TweenAnimationBuilder<Color?>(
                duration: _chipFade,
                curve: Curves.easeOut,
                tween: ColorTween(end: glyph),
                builder: (context, value, _) =>
                    Icon(icon, size: promoted ? 16 : 14, color: value ?? glyph),
              ),
            ),
            const SizedBox(width: AppConstants.spacingXs + 1),
          ],
          AnimatedDefaultTextStyle(
            duration: _chipFade,
            curve: Curves.easeOut,
            style:
                context.textTheme.labelLarge?.copyWith(
                  color: foreground,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ) ??
                const TextStyle(),
            child: Text(label),
          ),
        ],
      ),
    );
  }
}

/// A premium sliding-pill mode switch (Live Classes ↔ Course Content),
/// replacing the default [SegmentedButton] with brand-pink theming and an
/// animated selection indicator. Text-only labels (no leading icon) so each
/// label sits dead-center in its half — an icon on one side of the text would
/// throw the text itself off-center even though the icon+text group is
/// centered.
class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.mode});

  final LearnMode mode;

  static const _pillRadius = AppConstants.radius * 2 + 4;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      height: 46,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(_pillRadius),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            alignment: mode == LearnMode.liveClasses
                ? Alignment.centerLeft
                : Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.primary,
                  borderRadius: BorderRadius.circular(AppConstants.radius * 2),
                  boxShadow: [
                    BoxShadow(
                      color: colors.primary.withValues(alpha: 0.25),
                      blurRadius: 6,
                      spreadRadius: -2,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: [
              _ModeSegment(
                value: LearnMode.liveClasses,
                current: mode,
                label: 'Live Classes',
              ),
              _ModeSegment(
                value: LearnMode.courseContent,
                current: mode,
                label: 'Course Content',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ModeSegment extends StatelessWidget {
  const _ModeSegment({
    required this.value,
    required this.current,
    required this.label,
  });

  final LearnMode value;
  final LearnMode current;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final selected = value == current;
    final fg = selected ? colors.onPrimary : colors.onSurfaceVariant;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppConstants.radius * 2),
            onTap: selected
                ? null
                : () => context.read<LearnCubit>().setMode(value),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.spacingXs,
              ),
              child: Center(
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 200),
                  style:
                      context.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ) ??
                      TextStyle(color: fg),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Title + meta + description for the selected item. (The "Course content"
/// picker lives in the app bar.)
class _ItemHeader extends StatelessWidget {
  const _ItemHeader({required this.state});

  final LearnState state;

  @override
  Widget build(BuildContext context) {
    final isLive = state.mode == LearnMode.liveClasses;
    final module = state.selectedModule;
    final lesson = state.selectedLesson;

    final title = isLive
        ? (module?.title ?? 'Select a class')
        : (lesson?.title ?? 'Select a lesson');
    final description = isLive ? module?.description : lesson?.description;

    return AnimatedContentSwitcher(
      child: Padding(
        key: ValueKey(isLive ? module?.id : lesson?.id),
        padding: const EdgeInsets.fromLTRB(
          AppConstants.spacingLg,
          AppConstants.spacingMd,
          AppConstants.spacingLg,
          AppConstants.spacingSm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: context.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: AppConstants.spacingXs),
            if (isLive && module != null)
              _ModuleMeta(module: module)
            else if (!isLive && (lesson?.isPlayablePreview ?? false))
              Text(
                'Free preview',
                style: context.textTheme.labelMedium?.copyWith(
                  color: context.colors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            if (description != null && description.trim().isNotEmpty) ...[
              const SizedBox(height: AppConstants.spacingSm),
              Text(
                stripHtml(description),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ModuleMeta extends StatelessWidget {
  const _ModuleMeta({required this.module});

  final CourseModuleModel module;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Two different questions: *when* is this class (label), and is it worth
    // shouting about (fill + pulse). A locked class still says "Today" — the
    // student wants to know — but it says it quietly, in a wash, holding
    // still, with the lock panel below carrying the real news.
    final promote = module.isOpenToday;
    final (String label, Color color) = module.isLive
        ? ('Live now', colors.error)
        : module.isCompleted
        ? ('Completed', AppColors.successColor(context))
        : module.isToday
        ? ('Today', colors.primary)
        : ('Scheduled', colors.onSurfaceVariant);
    // The glyph belongs to the word "Today"; a calendar icon next to
    // "Completed" reads as a second, contradicting status. The strip below
    // still says which day this is.
    final today = label == 'Today';
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: promote ? color : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppConstants.radius),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (today) ...[
            Icon(
              Icons.today_rounded,
              size: 11,
              color: promote ? colors.onPrimary : color,
            ),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: context.textTheme.labelSmall?.copyWith(
              color: promote ? colors.onPrimary : color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );

    return Row(
      children: [
        // Today's badge breathes — the one thing on this card worth a second
        // glance. Every other status, locked included, is static.
        promote ? SoftPulse(child: badge) : badge,
        if (module.startsAt != null) ...[
          const SizedBox(width: AppConstants.spacingSm),
          Text(
            DateFormat.yMMMd().format(module.startsAt!.toLocal()),
            style: context.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

/// The Notes / Resources / Assignments / Announcements tabs for a module.
class _LiveClassTabs extends StatelessWidget {
  const _LiveClassTabs({required this.state, required this.header});

  final LearnState state;

  /// Scrolls away above the sub-tabs: the player and the class card.
  final Widget header;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DefaultTabController(
      length: 4,
      // One scroll for the whole view: dragging a tab's list carries the header
      // up with it, and only the sub-tab bar pins. A plain Column here left the
      // header fixed and gave a long list a letterbox to scroll inside.
      child: NestedScrollView(
        headerSliverBuilder: (context, _) => [
          SliverToBoxAdapter(child: header),
          // The absorber (paired with the injectors inside each tab) is what
          // tells the inner lists how much of them the pinned bar is covering,
          // so their first row doesn't hide underneath it.
          SliverOverlapAbsorber(
            handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
            sliver: SliverPersistentHeader(
              pinned: true,
              delegate: _PinnedTabBar(
                background: colors.surface,
                child: _subTabBar(context, colors),
              ),
            ),
          ),
        ],
        body: _tabBody(context),
      ),
    );
  }

  Widget _subTabBar(BuildContext context, ColorScheme colors) {
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          bottom: BorderSide(color: colors.outlineVariant, width: 0.5),
        ),
      ),
      child: TabBar(
        isScrollable: true,
        tabAlignment: TabAlignment.center,
        labelColor: colors.primary,
        unselectedLabelColor: colors.onSurfaceVariant,
        labelStyle: context.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: context.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
        ),
        labelPadding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingMd,
        ),
        // Clean label-width underline instead of the global full-tab pill,
        // which clips on the last item when the bar scrolls.
        indicatorSize: TabBarIndicatorSize.label,
        indicator: UnderlineTabIndicator(
          borderRadius: BorderRadius.circular(AppConstants.radius),
          borderSide: BorderSide(color: colors.primary, width: 2.5),
          insets: const EdgeInsets.only(bottom: 2),
        ),
        tabs: const [
          Tab(text: 'Notes'),
          Tab(text: 'Resources'),
          Tab(text: 'Assignments'),
          Tab(text: 'Announcements'),
        ],
      ),
    );
  }

  Widget _tabBody(BuildContext context) {
    return BlocBuilder<ModuleContentCubit, ModuleContentState>(
      builder: (context, content) {
        // A locked class was never fetched, and a course with no classes has
        // no "this class" to talk about — say which it is rather than claiming
        // the class has nothing in it.
        final hasClass = content.moduleId != null;
        String emptyText(String note) => content.locked
            ? 'This class unlocks when your enrollment is active.'
            : hasClass
            ? note
            : 'This course has no classes yet.';
        return AnimatedContentSwitcher(
          expand: true,
          child:
              content.status == ModuleContentStatus.loading ||
                  content.status == ModuleContentStatus.idle
              ? const _TabContentSkeleton(key: ValueKey('tab-loading'))
              : content.status == ModuleContentStatus.failure
              ? _TabContentError(
                  key: const ValueKey('tab-error'),
                  onRetry: () {
                    final id = content.moduleId;
                    if (id != null) {
                      context.read<ModuleContentCubit>().load(id, force: true);
                    }
                  },
                )
              : TabBarView(
                  key: const ValueKey('tab-content'),
                  children: [
                    _TabList(
                      empty: emptyText('No notes for this class yet.'),
                      items: content.notes,
                      builder: (n) => ModuleNoteTile(note: n),
                    ),
                    _TabList(
                      empty: emptyText('No resources for this class yet.'),
                      items: content.resources,
                      builder: (r) => ModuleResourceTile(resource: r),
                    ),
                    _TabList(
                      empty: emptyText('No assignments for this class yet.'),
                      items: content.assignments,
                      builder: (a) => ModuleAssignmentTile(
                        assignment: a,
                        submission: state.submissionFor(a.id),
                        onSubmit: () => _openSubmit(context, a),
                      ),
                    ),
                    _TabList(
                      empty: emptyText('No announcements for this class yet.'),
                      items: content.announcements,
                      builder: (a) => ModuleAnnouncementTile(announcement: a),
                    ),
                  ],
                ),
        );
      },
    );
  }

  void _openSubmit(BuildContext context, ModuleAssignmentModel assignment) {
    final learn = context.read<LearnCubit>();
    final existing = learn.state.submissionFor(assignment.id);
    AssignmentSubmitSheet.show(
      context,
      assignment: assignment,
      initialNotes: existing?.notes ?? '',
      initialLinks: existing?.links ?? const [],
      onSubmit: (draft) => learn.submitAssignment(
        assignment.id,
        notes: draft.notes,
        links: draft.links,
        files: draft.files,
      ),
    );
  }
}

/// Generic tab body: an empty state or a padded list of [items].
class _TabList<T> extends StatelessWidget {
  const _TabList({
    required this.items,
    required this.builder,
    required this.empty,
  });

  final List<T> items;
  final Widget Function(T item) builder;
  final String empty;

  @override
  Widget build(BuildContext context) {
    // Slivers rather than a ListView: the injector is what keeps this list's
    // first row clear of the pinned sub-tab bar above it. An empty tab still
    // scrolls, so the header can be dragged away from a tab with nothing in it.
    return CustomScrollView(
      slivers: [
        _tabOverlapInjector(context),
        if (items.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(AppConstants.spacingLg),
                child: Text(
                  empty,
                  textAlign: TextAlign.center,
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppConstants.spacingLg,
              AppConstants.spacingMd,
              AppConstants.spacingLg,
              AppConstants.spacingXl,
            ),
            sliver: SliverList.list(
              children: [for (final item in items) builder(item)],
            ),
          ),
      ],
    );
  }
}

/// Reserves the strip of this scroll view that the pinned sub-tab bar covers.
/// Every scrollable inside [_LiveClassTabs]'s body needs one, or its top row
/// starts underneath the bar.
Widget _tabOverlapInjector(BuildContext context) => SliverOverlapInjector(
  handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
);

/// Placeholder rows shown while a module's tab content is loading.
class _TabContentSkeleton extends StatelessWidget {
  const _TabContentSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        _tabOverlapInjector(context),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            AppConstants.spacingLg,
            AppConstants.spacingMd,
            AppConstants.spacingLg,
            AppConstants.spacingXl,
          ),
          sliver: SliverList.list(
            children: const [
              ShimmerBox(height: 76),
              SizedBox(height: AppConstants.spacingSm),
              ShimmerBox(height: 76),
              SizedBox(height: AppConstants.spacingSm),
              ShimmerBox(height: 76),
            ],
          ),
        ),
      ],
    );
  }
}

/// Shown in place of the tabs when the module's content couldn't be fetched —
/// distinct from an empty module, which renders each tab's own empty text.
class _TabContentError extends StatelessWidget {
  const _TabContentError({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        _tabOverlapInjector(context),
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(AppConstants.spacingLg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.cloud_off_rounded,
                    size: 32,
                    color: context.colors.onSurfaceVariant,
                  ),
                  const SizedBox(height: AppConstants.spacingSm),
                  Text(
                    "Couldn't load this class's materials.",
                    textAlign: TextAlign.center,
                    style: context.textTheme.bodyMedium?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppConstants.spacingSm),
                  CustomButton.outlined(text: 'Retry', onPressed: onRetry),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Course Content mode has no per-lesson tabs — just the lesson description and
/// the picker (in the header). This fills the space below.
class _CourseContentBody extends StatelessWidget {
  const _CourseContentBody({required this.state});

  final LearnState state;

  @override
  Widget build(BuildContext context) {
    final lesson = state.selectedLesson;
    final locked = lesson?.isLocked ?? true;
    final plain = lesson?.isPlain ?? false;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spacingLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              locked
                  ? Icons.lock_outline_rounded
                  : plain
                  ? Icons.article_outlined
                  : Icons.play_circle_outline,
              size: 40,
              color: context.colors.onSurfaceVariant,
            ),
            const SizedBox(height: AppConstants.spacingSm),
            Text(
              locked
                  ? 'This lesson unlocks when you enroll.'
                  : plain
                  ? 'This lesson has no video.'
                  : 'Browse the curriculum to pick your next lesson.',
              textAlign: TextAlign.center,
              style: context.textTheme.bodyMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            if (!locked) ...[
              const SizedBox(height: AppConstants.spacingMd),
              CustomButton.outlined(
                text: 'Browse curriculum',
                isFullWidth: false,
                icon: const Icon(Icons.menu_book_rounded, size: 18),
                onPressed: () =>
                    ModuleListSheet.show(context, context.read<LearnCubit>()),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Everything above the sub-tabs — the player, when there's something to play,
/// and the class card. Handed to [_LiveClassTabs] as its scrolling header, so
/// it travels with the list rather than holding the top of the screen.
class _LiveClassHeader extends StatelessWidget {
  const _LiveClassHeader({required this.state});

  final LearnState state;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.selectedVideoUrl != null)
          LearnPlayer(
            videoUrl: state.selectedVideoUrl,
            placeholder: const SizedBox.shrink(),
          ),
        FadeSlideIn(
          delay: const Duration(milliseconds: 70),
          // With the inline player disabled above, the hero card is what
          // carries "Join live class" / "Watch recording" — without it those
          // actions have nowhere to live on this screen.
          child: _ClassHero(state: state),
        ),
      ],
    );
  }
}

/// Holds the sub-tab bar still while the header scrolls up behind it. Fixed
/// height (min == max), so it pins rather than collapsing.
class _PinnedTabBar extends SliverPersistentHeaderDelegate {
  const _PinnedTabBar({required this.child, required this.background});

  final Widget child;

  /// Painted behind the bar — a pinned header over a scrolling list has to be
  /// opaque or the rows show through it.
  final Color background;

  static const double _height = kTextTabBarHeight;

  @override
  double get minExtent => _height;

  @override
  double get maxExtent => _height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) =>
      SizedBox(
        height: _height,
        child: ColoredBox(color: background, child: child),
      );

  @override
  bool shouldRebuild(covariant _PinnedTabBar oldDelegate) =>
      oldDelegate.child != child || oldDelegate.background != background;
}

/// The hero card for the selected class: day badge + status, title, schedule,
/// brief, and the class actions.
///
/// This is where "Join live class" / "Watch recording" live now that the inline
/// player is disabled — the old `_PlayerPlaceholder` used to own them.
class _ClassHero extends StatelessWidget {
  const _ClassHero({required this.state});

  final LearnState state;

  @override
  Widget build(BuildContext context) {
    final module = state.selectedModule;
    if (module == null) return const SizedBox.shrink();
    return AnimatedContentSwitcher(
      child: Padding(
        key: ValueKey(module.id),
        padding: const EdgeInsets.fromLTRB(
          AppConstants.spacingMd,
          AppConstants.spacingMd,
          AppConstants.spacingMd,
          AppConstants.spacingXs,
        ),
        child: _HeroCard(
          module: module,
          dayLabel: state.selectedDayLabel,
          // Only a locked class needs one, and only when the backend actually
          // sent a bundle covering it that this student hasn't bought.
          unlockBundle: module.isLocked && state.canUnlock(module.id)
              ? state.bundleFor(module.id)
              : null,
          paymentInReview:
              module.isLocked && state.paymentInReviewFor(module.id) != null,
          onUnlock: () => _openUnlockSheet(context, state),
        ),
      ),
    );
  }
}

/// Opens the same checkout sheet the course-detail CTA uses, minus the "Full
/// course" plan: the student is already enrolled in part of this course, so
/// what's on the menu is the installments — the ones they own shown as owned,
/// the rest for sale.
void _openUnlockSheet(BuildContext context, LearnState state) {
  PaymentMethodSheet.show(
    context,
    courseId: state.courseId ?? 0,
    courseTitle: state.courseTitle,
    // Only ever read by the "Full course" plan, which isn't offered here.
    displayPrice: 0,
    bundles: state.bundles,
    allowFullCourse: false,
  );
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.module,
    required this.dayLabel,
    this.unlockBundle,
    this.paymentInReview = false,
    required this.onUnlock,
  });

  final CourseModuleModel module;
  final String? dayLabel;

  /// The payment that would unlock this class is with an admin — say so
  /// instead of offering to sell it again.
  final bool paymentInReview;

  /// The installment that would unlock this class, when it's locked and still
  /// purchasable. Null in every other case, and the hero falls back to a plain
  /// lock notice.
  final CourseBundleModel? unlockBundle;
  final VoidCallback onUnlock;

  Future<void> _join(BuildContext context) async {
    final opened = await openExternalUrl(module.liveClassUrl);
    if (!opened && context.mounted) {
      context.showSnackBar("Couldn't open the live class", isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final description = module.description?.trim();
    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.primary.withValues(alpha: 0.08),
            colors.primary.withValues(alpha: 0.02),
          ],
        ),
        borderRadius: BorderRadius.circular(AppConstants.radius + 8),
        border: Border.all(color: colors.primary.withValues(alpha: 0.16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppConstants.spacingSm,
            runSpacing: AppConstants.spacingXs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (dayLabel != null) _DayBadge(label: dayLabel!),
              _ModuleMeta(module: module),
            ],
          ),
          const SizedBox(height: AppConstants.spacingSm + 2),
          Text(
            module.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.25,
            ),
          ),
          // Title and its description read as one block; the schedule panel
          // sits under both rather than wedged between them.
          if (description != null && description.isNotEmpty) ...[
            const SizedBox(height: AppConstants.spacingXs),
            Text(
              stripHtml(description),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ],
          // When the class runs is the thing a student came here to check, so
          // it gets a panel of its own rather than a caption under the title.
          _ClassTimeStrip(module: module),
          _HeroActions(
            module: module,
            onJoin: () => _join(context),
            unlockBundle: unlockBundle,
            paymentInReview: paymentInReview,
            onUnlock: onUnlock,
          ),
        ],
      ),
    );
  }
}

/// When the class runs, given its own panel in the hero card: the clock ("7:00
/// – 8:00 PM") loud, the day underneath it, and today's countdown docked on the
/// right. Renders nothing at all when the module carries no times.
class _ClassTimeStrip extends StatelessWidget {
  const _ClassTimeStrip({required this.module});

  final CourseModuleModel module;

  /// The timestamp is the day this actually ran; [CourseModuleModel.isToday]
  /// covers the class that carries no date at all and only says so through its
  /// status.
  String _day(DateTime at) =>
      (at.isToday || module.isToday) ? 'Today' : DateFormat.MMMEd().format(at);

  @override
  Widget build(BuildContext context) {
    final start = module.startsAt?.toLocal();
    final end = module.endsAt?.toLocal();
    if (start == null && end == null) return const SizedBox.shrink();

    final colors = context.colors;
    final time = DateFormat.jm();
    // A class that only reported when it finished still gets a panel — it just
    // reads as an end rather than a window.
    final clock = start == null
        ? time.format(end!)
        : end == null
        ? time.format(start)
        : '${time.format(start)} – ${time.format(end)}';
    final anchor = start ?? end!;
    final day = start == null ? 'Ended · ${_day(anchor)}' : _day(anchor);

    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.spacingSm + 2),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingSm + 2,
          vertical: AppConstants.spacingSm,
        ),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(AppConstants.radius + 4),
          border: Border.all(color: colors.primary.withValues(alpha: 0.22)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppConstants.spacingXs + 1),
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.schedule_rounded,
                size: 16,
                color: colors.primary,
              ),
            ),
            const SizedBox(width: AppConstants.spacingSm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    clock,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      height: 1.15,
                    ),
                  ),
                  Text(
                    day,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            // Collapses to nothing on any day but the class's own, and owns its
            // ticker so the second hand stops inside this panel.
            ClassCountdown(startsAt: module.startsAt, endsAt: module.endsAt),
          ],
        ),
      ),
    );
  }
}

/// The pink "D3" badge that ties the hero card back to the selected tab.
class _DayBadge extends StatelessWidget {
  const _DayBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: colors.primary,
        borderRadius: BorderRadius.circular(AppConstants.radius * 2),
      ),
      child: Text(
        label.toUpperCase(),
        style: context.textTheme.labelSmall?.copyWith(
          color: colors.onPrimary,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

/// The single way into the class: join link, else recording, else a note
/// saying the link isn't up yet. One class, one primary action — the live link
/// wins whenever the backend still carries it (`GET /courses/:id/modules/:id`
/// keeps `joinClassUrl` after a class ends, and an empty `recordedClassUrl` is
/// sent as `""`, not null).
class _HeroActions extends StatelessWidget {
  const _HeroActions({
    required this.module,
    required this.onJoin,
    this.unlockBundle,
    this.paymentInReview = false,
    required this.onUnlock,
  });

  final CourseModuleModel module;
  final VoidCallback onJoin;
  final CourseBundleModel? unlockBundle;
  final bool paymentInReview;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    if (module.isLocked) {
      if (paymentInReview) {
        return const _HeroNote(
          icon: Icons.hourglass_top_rounded,
          title: 'Your payment is in review',
          caption:
              'This class unlocks as soon as an admin approves your payment.',
        );
      }
      final bundle = unlockBundle;
      // Nothing to sell — either the course sends no bundles or the one
      // covering this class is already bought and access hasn't landed yet.
      // Say so plainly rather than dangling a button that leads nowhere.
      if (bundle == null) {
        return const _HeroNote(
          icon: Icons.lock_outline_rounded,
          title: 'Locked for now',
          caption: 'This class unlocks when your enrollment is active.',
        );
      }
      final free = bundle.priceValue == 0;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _HeroNote(
            icon: Icons.lock_outline_rounded,
            title: 'Locked for now',
            caption:
                '${bundle.displayTitle} covers this class '
                '(${bundle.moduleIds.length} '
                'class${bundle.moduleIds.length > 1 ? 'es' : ''}).',
          ),
          _HeroAction(
            child: CustomButton(
              text: free
                  ? 'Unlock for free'
                  : 'Unlock for Rs. ${bundle.priceValue.toStringAsFixed(0)}',
              icon: const Icon(Icons.lock_open_rounded, size: 18),
              onPressed: onUnlock,
            ),
          ),
        ],
      );
    }

    // A physical class has nowhere to "join" — what the student needs is
    // where to be and when to be there.
    if (module.isPhysical && !module.hasRecording) {
      return _PhysicalClassCard(module: module);
    }

    // The backend's `canJoin` is the gate: a link exists only once the teacher
    // has started the class, and a finished class keeps its link but is over.
    if (module.isJoinable) {
      return _HeroAction(
        child: CustomButton(
          text: module.isLive ? 'Join live class' : 'Join class',
          icon: const Icon(Icons.videocam_rounded, size: 18),
          onPressed: onJoin,
        ),
      );
    }

    if (module.hasRecording) {
      // Only YouTube plays inside the app. Drive links (and anything else the
      // instructor pastes in) are handed to the browser or their owning app —
      // they need a signed-in session the in-app player can't provide.
      final url = module.recordedClassUrl;
      final inApp = isYouTubeLink(url);
      return _HeroAction(
        child: CustomButton(
          text: inApp ? 'Watch recording' : 'Open recording',
          icon: Icon(
            inApp ? Icons.play_arrow_rounded : Icons.open_in_new_rounded,
            size: inApp ? 20 : 18,
          ),
          onPressed: inApp
              ? () => openVideoPlayer(context, url: url, title: module.title)
              : () => _openRecordingExternally(context, url),
        ),
      );
    }

    if (module.isLiveCompleted) {
      return _HeroNote(
        icon: Icons.event_available_rounded,
        title: module.completedNoteText,
        caption: 'A recording shows up here if your instructor posts one.',
      );
    }

    return _HeroNote(
      icon: Icons.link_off_rounded,
      title: 'Join class link not available yet',
      caption: module.canJoin == false && module.hasLiveClass
          ? 'Join opens once your instructor starts the class.'
          : 'It shows up here the moment your instructor publishes it.',
    );
  }
}

/// Where and when to turn up for a physical class — drawn in place of the
/// Join button, since there is no link to open.
class _PhysicalClassCard extends StatelessWidget {
  const _PhysicalClassCard({required this.module});

  final CourseModuleModel module;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final location = module.location;
    final reporting = module.reportingTime;
    return _HeroAction(
      child: Container(
        padding: const EdgeInsets.all(AppConstants.spacingMd),
        decoration: BoxDecoration(
          color: colors.surface.withValues(alpha: 0.75),
          borderRadius: BorderRadius.circular(AppConstants.radius + 4),
          border: Border.all(color: colors.primary.withValues(alpha: 0.22)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              module.isLiveCompleted
                  ? module.completedNoteText
                  : 'In-person class',
              style: context.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppConstants.spacingSm),
            _PhysicalRow(
              icon: Icons.place_rounded,
              label: 'Location',
              value: location ?? 'To be announced',
            ),
            const SizedBox(height: AppConstants.spacingXs),
            _PhysicalRow(
              icon: Icons.schedule_rounded,
              label: 'Reporting time',
              value: reporting ?? 'To be announced',
            ),
          ],
        ),
      ),
    );
  }
}

class _PhysicalRow extends StatelessWidget {
  const _PhysicalRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: colors.primary),
        const SizedBox(width: AppConstants.spacingSm),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$label: ',
                  style: context.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                TextSpan(
                  text: value,
                  style: context.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Hands a non-embeddable recording to the browser / owning app, telling the
/// student when the platform refuses it rather than failing silently.
Future<void> _openRecordingExternally(BuildContext context, String? url) async {
  final opened = await openExternalUrl(url);
  if (!opened && context.mounted) {
    context.showSnackBar("Couldn't open this recording", isError: true);
  }
}

/// Spacing wrapper so every hero action sits the same distance below the copy.
class _HeroAction extends StatelessWidget {
  const _HeroAction({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppConstants.spacingMd),
    child: child,
  );
}

/// Panel shown where the hero has no action to offer. Deliberately shaped like
/// the button it replaces — same footprint, same rhythm — so the card doesn't
/// collapse into a stray grey sentence when a link is missing.
class _HeroNote extends StatelessWidget {
  const _HeroNote({
    required this.icon,
    required this.title,
    required this.caption,
  });

  final IconData icon;
  final String title;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return _HeroAction(
      child: Container(
        padding: const EdgeInsets.all(AppConstants.spacingMd),
        decoration: BoxDecoration(
          color: colors.surface.withValues(alpha: 0.75),
          borderRadius: BorderRadius.circular(AppConstants.radius + 4),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.onSurfaceVariant.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 18, color: colors.onSurfaceVariant),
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
                    caption,
                    style: context.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
