import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../../advertisement/index.dart';
import '../../../auth/cubit/auth_cubit.dart';
import '../../../home/index.dart';
import '../../../notification/index.dart';
import '../../../profile/cubit/profile_cubit.dart';
import '../../../wishlist/index.dart';

/// Hosts the bottom-nav tabs (Home / Explore / My Learning / Wishlist /
/// Profile) as a [StatefulShellRoute], so each tab keeps its own navigation
/// stack and scroll position when switching between them.
///
/// Provides three app-wide cubits here so tabs share state instead of
/// refetching: the [WishlistCubit] (heart state across every course card), the
/// [HomeCubit] (the Home dashboard's data — categories included — reused by the
/// Explore tab so `/categories` is fetched once) and the [NotificationCubit]
/// (the bell badge, plus the SSE stream and FCM registration behind it).
class MainNavigationScreen extends StatelessWidget {
  const MainNavigationScreen({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    // Fetch the wishlist once for the signed-in user. `ensureLoaded` is a no-op
    // for guests (the cubit gates the `/wishlists` call on the auth state).
    final wishlistCubit = locator<WishlistCubit>()..ensureLoaded();
    // Load the Home dashboard once, up here, so the Home and Explore tabs read
    // the same categories (and everything else) without a duplicate fetch.
    // This relies on HomeCubit being a *singleton*: `build` re-runs on every
    // router refresh, so a per-call instance would restart the fetch each time.
    final homeCubit = locator<HomeCubit>()..ensureLoaded();
    // Opens the notification session: first page + unread count, the SSE feed
    // and the device's FCM registration. Also a no-op for guests.
    final notificationCubit = locator<NotificationCubit>()..ensureLoaded();
    // The promo inventory warms here so the ads are ready before Home asks
    // for them. `AdvertisementStrip` binds to the same singleton directly, so
    // it needs no provider — see its `bloc:` argument.
    locator<AdvertisementCubit>().ensureLoaded();
    // The student's saved learning interests back the "Your interests" chips
    // on Home, and they live on [ProfileCubit]. Warming it here rather than
    // only on the Profile tab is what lets those chips render on a cold start
    // — otherwise the fallback behind them is empty until the student happens
    // to open their profile. Gated on the session: a guest has no profile and
    // the call would only 401.
    if (locator<AuthCubit>().state.isAuthenticated) {
      locator<ProfileCubit>().ensureLoaded();
    }
    return MultiBlocProvider(
      providers: [
        BlocProvider<HomeCubit>.value(value: homeCubit),
        BlocProvider<WishlistCubit>.value(value: wishlistCubit),
        BlocProvider<NotificationCubit>.value(value: notificationCubit),
      ],
      child: BlocListener<WishlistCubit, WishlistState>(
        listenWhen: (previous, current) =>
            previous.feedbackId != current.feedbackId,
        listener: (context, state) {
          final message = state.feedback;
          if (message != null) context.showSnackBar(message, isError: true);
        },
        child: _PushTapListener(
          cubit: notificationCubit,
          // Android reads "does the app handle back?" off the *root*
          // navigator's top route, and that route is this shell — the tab
          // screens' own back handling lives one navigator deeper, where the
          // platform can't see it. Without this the system takes the gesture
          // for itself and closes the app before Flutter is ever asked.
          //
          // The press still reaches the tab screen first (go_router pops the
          // innermost navigator first), so this callback is the fallback for
          // the rare tab that isn't wrapped in a BaseScaffoldWrapper.
          child: PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              ExitConfirmation.handleBack(context);
            },
            child: Scaffold(
              // Let the tab bodies extend behind the floating pill; each
              // screen's SafeArea (via BaseScaffoldWrapper) still keeps content
              // clear of it.
              extendBody: true,
              body: navigationShell,
              bottomNavigationBar: _FloatingNavBar(
                currentIndex: navigationShell.currentIndex,
                onSelect: (index) => navigationShell.goBranch(
                  index,
                  initialLocation: index == navigationShell.currentIndex,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Routes a tapped push notification to whatever it points at.
///
/// The payload's `data` block carries the server-computed `deepLink`, so a tap
/// lands on the actual course/module/thread rather than a generic inbox. A
/// notification with no destination opens as a popup (its image and message);
/// only one of an unknown type, or with no id to load, falls back to the
/// notifications list, which the cubit has already re-fetched by the time this
/// fires.
///
/// Covers all three delivery states: foreground and background taps arrive on
/// [NotificationCubit.onPushOpened], while the tap that launched the app from a
/// terminated state is parked on the cubit and drained here on subscribe (it
/// can resolve before this widget exists).
///
/// Lives inside the shell so it's mounted for the whole signed-in session.
class _PushTapListener extends StatefulWidget {
  const _PushTapListener({required this.cubit, required this.child});

  final NotificationCubit cubit;
  final Widget child;

  @override
  State<_PushTapListener> createState() => _PushTapListenerState();
}

class _PushTapListenerState extends State<_PushTapListener> {
  StreamSubscription<PushMessage>? _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = widget.cubit.onPushOpened.listen(_handle);

    final pending = widget.cubit.takePendingPushOpen();
    if (pending != null) {
      // Wait for the first frame: on a cold start the router is still settling
      // its redirect, and pushing a route into that races the guard.
      WidgetsBinding.instance.addPostFrameCallback((_) => _handle(pending));
    }
  }

  void _handle(PushMessage message) {
    if (!mounted) return;
    if (NotificationDeepLink.openPush(message.data)) return;

    // Nowhere to navigate: show the notification itself — image, message,
    // Close — loaded by the id the push carries. A type this build doesn't
    // know stays a plain item and falls through to the list below.
    final id = message.notificationId;
    final type = NotificationType.fromWire(message.data['type']?.toString());
    if (id != null && type != NotificationType.unknown) {
      NotificationPopup.show(context, id: id);
      return;
    }

    // No destination — open the list, unless it's already on screen.
    if (NotificationDeepLink.currentLocation == AppRoutes.notificationsPath) {
      return;
    }
    context.pushNamed(AppRoutes.notifications);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// iOS-style "liquid glass" floating tab bar: a frosted white stadium pill,
/// icon-only, with the active tab marked by its filled pink icon. The crystal
/// lens — a translucent bubble that pokes out past the bar's edges with an
/// iridescent rim — appears **only while touching**: press/hold or swipe and
/// it pops in, follows the finger with haptic ticks at each tab, then snaps
/// to the nearest tab and fades away on release.
class _FloatingNavBar extends StatefulWidget {
  const _FloatingNavBar({required this.currentIndex, required this.onSelect});

  final int currentIndex;
  final ValueChanged<int> onSelect;

  @override
  State<_FloatingNavBar> createState() => _FloatingNavBarState();
}

class _FloatingNavBarState extends State<_FloatingNavBar> {
  /// Tab slots, in branch order (labels are semantics-only — no visible text).
  static const List<({IconData icon, IconData selectedIcon, String label})>
  _items = [
    (
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
      label: 'Home',
    ),
    // A magnifying glass, not a compass: the tab is where search lives, and
    // the compass read as "map" to people looking for it. The *selected*
    // state is the same glass — `saved_search` adds a little clock to it and
    // reads as "search history", so the icon appeared to change meaning the
    // moment you tapped it. Selection is already shown by the pill.
    (
      icon: Icons.search_rounded,
      selectedIcon: Icons.search_rounded,
      label: 'Explore',
    ),
    (
      icon: Icons.play_circle_outline_rounded,
      selectedIcon: Icons.play_circle_rounded,
      label: 'My Learning',
    ),
    (
      icon: Icons.favorite_border_rounded,
      selectedIcon: Icons.favorite_rounded,
      label: 'Wishlist',
    ),
    (
      icon: Icons.account_circle_outlined,
      selectedIcon: Icons.account_circle_rounded,
      label: 'Profile',
    ),
  ];

  static const double _barHeight = 60;

  /// Inner padding of the pill — the icon row (and lens track) sit inside it.
  static const double _inset = AppConstants.spacingXs + 2;

  /// How far the lens pokes out above/below the bar (the iOS lens overflow).
  static const double _lensOverflow = 7;

  // ── Lens shape knobs (tweak these three to reshape the glass) ─────────────
  /// Lens width — larger = more oval/stretched. Wider than one tab slot so it
  /// overlaps its neighbours through the glass, like iOS's liquid glass.
  static const double _lensWidth = 70;

  /// Lens height — smaller (vs. width) = more oval.
  static const double _lensHeight = 60;

  /// Corner radius of the lens. Small = rounded-rect; set to [_lensHeight] / 2
  /// (23) for a full stadium/capsule.
  static const double _lensRadius = 32;

  /// Continuous lens position in slot units (0 … items-1) while dragging;
  /// null when resting on [widget.currentIndex].
  double? _dragPos;

  /// Slot currently under the finger during a drag (icon preview + haptics).
  int? _hovered;

  bool get _dragging => _dragPos != null;

  /// Maps a finger x (local to the pill) to a continuous slot position.
  double _posFromDx(double dx, double width) {
    final slotWidth = (width - _inset * 2) / _items.length;
    final pos = (dx - _inset) / slotWidth - 0.5;
    return pos.clamp(0.0, (_items.length - 1).toDouble());
  }

  void _updateDrag(double dx, double width) {
    final pos = _posFromDx(dx, width);
    final hovered = pos.round();
    if (hovered != _hovered) HapticFeedback.selectionClick();
    setState(() {
      _dragPos = pos;
      _hovered = hovered;
    });
  }

  void _startDrag(double dx, double width) {
    HapticFeedback.lightImpact();
    _updateDrag(dx, width);
  }

  /// Release: snap the lens to the nearest tab and select it.
  void _endDrag() {
    final target = _hovered;
    setState(() {
      _dragPos = null;
      _hovered = null;
    });
    if (target != null && target != widget.currentIndex) {
      widget.onSelect(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final active = _hovered ?? widget.currentIndex;
    final lensPos = _dragPos ?? widget.currentIndex.toDouble();

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppConstants.spacingMd + AppConstants.spacingXs,
          0,
          AppConstants.spacingMd + AppConstants.spacingXs,
          AppConstants.spacingMd,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return GestureDetector(
              // Press-and-hold or a horizontal swipe both pick the lens up;
              // plain taps still fall through to the per-item detectors.
              onHorizontalDragStart: (d) =>
                  _startDrag(d.localPosition.dx, width),
              onHorizontalDragUpdate: (d) =>
                  _updateDrag(d.localPosition.dx, width),
              onHorizontalDragEnd: (_) => _endDrag(),
              onHorizontalDragCancel: _endDrag,
              onLongPressStart: (d) => _startDrag(d.localPosition.dx, width),
              onLongPressMoveUpdate: (d) =>
                  _updateDrag(d.localPosition.dx, width),
              onLongPressEnd: (_) => _endDrag(),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  DecoratedBox(
                    // The shadow lives outside the clip so it isn't cut off.
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(100),
                      boxShadow: [
                        BoxShadow(
                          color: colors.onSurface.withValues(alpha: 0.12),
                          blurRadius: 28,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(100),
                      child: BackdropFilter(
                        // Frosted glass: blur the content scrolling behind.
                        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                        child: Container(
                          height: _barHeight,
                          padding: const EdgeInsets.all(_inset),
                          decoration: BoxDecoration(
                            color: colors.surface.withValues(alpha: 0.82),
                            borderRadius: BorderRadius.circular(100),
                            border: Border.all(
                              color: colors.outlineVariant,
                              width: 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              for (final (index, item) in _items.indexed)
                                Expanded(
                                  child: _NavItem(
                                    icon: item.icon,
                                    selectedIcon: item.selectedIcon,
                                    label: item.label,
                                    selected: index == active,
                                    // While dragging, the hovered icon rides
                                    // inside the lens instead — hide the copy
                                    // underneath so it isn't seen blurred
                                    // through the glass.
                                    hidden: _dragging && index == _hovered,
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      widget.onSelect(index);
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // The crystal lens: rides above the icons and overflows the
                  // bar's top/bottom edges. It only exists while the finger is
                  // down — pops in on press, follows the drag, and fades away
                  // on release, leaving the plain pink active icon.
                  Positioned(
                    top: -_lensOverflow,
                    bottom: -_lensOverflow,
                    left: 0,
                    right: 0,
                    child: IgnorePointer(
                      child: AnimatedOpacity(
                        opacity: _dragging ? 1 : 0,
                        duration: reduceMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 180),
                        curve: Curves.easeOut,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: _inset,
                          ),
                          child: AnimatedAlign(
                            duration: _dragging || reduceMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 300),
                            curve: Curves.easeOutCubic,
                            alignment: Alignment(
                              -1 + lensPos * (2 / (_items.length - 1)),
                              0,
                            ),
                            child: FractionallySizedBox(
                              widthFactor: 1 / _items.length,
                              child: Center(
                                child: OverflowBox(
                                  minWidth: _lensWidth,
                                  maxWidth: _lensWidth,
                                  minHeight: _lensHeight,
                                  maxHeight: _lensHeight,
                                  child: _GlassLens(
                                    lifted: _dragging,
                                    reduceMotion: reduceMotion,
                                    radius: _lensRadius,
                                    // The hovered icon travels with the lens,
                                    // above the blur — crystal clear.
                                    child: _dragging
                                        ? Icon(
                                            _items[active].selectedIcon,
                                            size: 25,
                                            color: colors.primary,
                                          )
                                        : null,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// One icon slot in the pill: the active (or drag-hovered) tab shows the
/// filled icon tinted with the brand pink under the glass lens; inactive
/// icons are muted grey outlines.
class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.hidden = false,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// True while the drag lens hovers this slot — the icon is drawn inside the
  /// lens instead, so the in-row copy hides (keeping its layout slot).
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      label: label,
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          // The lens slides in the parent Stack; here the icon just swaps
          // outline → filled with a quick fade+scale pop.
          child: Opacity(
            opacity: hidden ? 0 : 1,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              switchInCurve: Curves.easeOutBack,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: ScaleTransition(scale: animation, child: child),
              ),
              child: Icon(
                selected ? selectedIcon : icon,
                key: ValueKey<bool>(selected),
                size: 25,
                color: selected ? colors.primary : colors.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The iOS-style crystal lens: a translucent capsule (a wide oval, like iOS's
/// liquid glass) with a glossy top-left highlight and an iridescent rim,
/// shown only while the finger is on the bar. While lifted it scales up,
/// gains a soft backdrop blur, and carries the hovered tab's icon *above*
/// the blur ([child]) so it stays crystal clear.
class _GlassLens extends StatelessWidget {
  const _GlassLens({
    required this.lifted,
    required this.reduceMotion,
    required this.radius,
    this.child,
  });

  final bool lifted;
  final bool reduceMotion;

  /// Corner radius of the lens capsule (driven by `_lensRadius`).
  final double radius;

  /// While dragging, the hovered tab's filled icon rides inside the lens,
  /// drawn on top of the blur.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Glossy sheen: bright at the top-left, clear in the middle, a faint
    // bounce-light at the bottom-right.
    final glass = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.fromRGBO(255, 255, 255, 0.40),
            Color.fromRGBO(255, 255, 255, 0.05),
            Color.fromRGBO(255, 255, 255, 0.28),
          ],
        ),
      ),
    );
    return AnimatedScale(
      scale: lifted ? 1.15 : 1.0,
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 220),
      curve: Curves.easeOutBack,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            // The refraction blur exists only while the lens is lifted; at
            // rest the glass is perfectly clear (and cheap to render).
            child: lifted
                ? BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 2.5, sigmaY: 2.5),
                    child: glass,
                  )
                : glass,
          ),
          CustomPaint(
            painter: _LensRimPainter(accent: colors.primary, radius: radius),
          ),
          if (child != null) Center(child: child),
        ],
      ),
    );
  }
}

/// Paints the lens's edge: a thin iridescent sweep (white → brand accent →
/// cool blue → white, like light catching curved glass) plus a soft inner
/// white glow.
class _LensRimPainter extends CustomPainter {
  const _LensRimPainter({required this.accent, required this.radius});

  final Color accent;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    // Rounded-rect outline matching the lens corners.
    final capsule = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(1.5),
      Radius.circular(radius),
    );

    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2)
      ..shader = SweepGradient(
        colors: [
          Colors.white.withValues(alpha: 0.95),
          accent.withValues(alpha: 0.30),
          Colors.white.withValues(alpha: 0.70),
          Colors.lightBlueAccent.withValues(alpha: 0.30),
          Colors.white.withValues(alpha: 0.95),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRRect(capsule, rim);

    final innerGlow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4)
      ..color = Colors.white.withValues(alpha: 0.30);
    canvas.drawRRect(capsule.deflate(4), innerGlow);
  }

  @override
  bool shouldRepaint(_LensRimPainter oldDelegate) =>
      oldDelegate.accent != accent || oldDelegate.radius != radius;
}
