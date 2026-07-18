import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:linking_dreams/config/router/app_routes.dart';
import 'package:linking_dreams/core/index.dart';

import '../../onboarding_gate.dart';
import '../widgets/animated_onboarding_illustration.dart';

/// The welcome tour shown once, before the app opens, on first launch.
///
/// Three swipeable pages introduce Linking Dreams to a new (adult) student:
/// the breadth of languages, expert-led courses, and measurable progress. On
/// finishing — via "Get Started" or "Skip" — the [OnboardingGate] is marked
/// complete (so this never shows again) and the router hands off to sign-in.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with TickerProviderStateMixin {
  final _controller = PageController();
  int _page = 0;

  /// One-shot reveal for the *chrome* (top bar + bottom controls), so the frame
  /// eases into place on first launch rather than snapping in. The illustration
  /// and page copy run their own, later-staggered entrances.
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  /// A slow, perpetual "breathing" driver for the glow behind the primary CTA.
  /// It runs throughout, but the glow only *shows* on the final page (see
  /// [_CtaGlow]), where it gently invites the finishing tap.
  late final AnimationController _ctaGlow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  /// A one-shot confetti burst, fired the first time the learner reaches the
  /// final page — a small, well-earned celebration for finishing the tour.
  late final AnimationController _celebrate = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  bool _celebrated = false;
  bool _reduceMotion = false;

  static const _pages = <_OnboardingPageData>[
    _OnboardingPageData(
      asset: AppAssets.onboardingLanguages,
      title: 'Speak the world’s\nlanguages',
      body:
          'From French to Mandarin, start any language with a path built around '
          'the way adults actually learn.',
    ),
    _OnboardingPageData(
      asset: AppAssets.onboardingMentors,
      title: 'Learn from\nexpert mentors',
      body:
          'Structured courses and live classes led by qualified instructors — '
          'guidance at every step, not just a stack of videos.',
    ),
    _OnboardingPageData(
      asset: AppAssets.onboardingProgress,
      title: 'Reach real,\ncertified fluency',
      body:
          'Track your progress against recognised levels and earn certificates '
          'that show how far you’ve come.',
    ),
  ];

  bool get _isLast => _page == _pages.length - 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_reduceMotion) {
      _intro.value = 1;
      _ctaGlow.stop();
    } else {
      if (_intro.value == 0 && !_intro.isAnimating) _intro.forward();
      if (!_ctaGlow.isAnimating) _ctaGlow.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _intro.dispose();
    _ctaGlow.dispose();
    _celebrate.dispose();
    super.dispose();
  }

  void _next() {
    if (_isLast) {
      HapticFeedback.mediumImpact();
      _finish();
      return;
    }
    _controller.nextPage(
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
    );
  }

  /// Reacts to a settled page change: a light haptic tick for every page, plus
  /// a one-time confetti burst + firmer haptic the first time the last page is
  /// reached — the dopamine payoff for making it to the end of the tour.
  void _onPageChanged(int i) {
    setState(() => _page = i);
    if (i == _pages.length - 1 && !_celebrated) {
      _celebrated = true;
      if (!_reduceMotion) {
        HapticFeedback.mediumImpact();
        _celebrate.forward(from: 0);
      }
    } else {
      HapticFeedback.selectionClick();
    }
  }

  Future<void> _finish() async {
    // Marking the gate complete triggers the router's redirect, but we also
    // navigate explicitly so the hand-off to sign-in is immediate.
    await locator<OnboardingGate>().complete();
    if (mounted) context.goNamed(AppRoutes.login);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = context.textTheme;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: context.isDarkTheme
            ? Brightness.light
            : Brightness.dark,
        statusBarBrightness: context.isDarkTheme
            ? Brightness.dark
            : Brightness.light,
      ),
      child: Scaffold(
        body: Stack(
          children: [
            // A living, page-reactive wash of colour behind everything — its
            // tint eases from teal → pink → gold as you swipe between scenes, so
            // the whole screen feels like one cohesive, breathing surface.
            Positioned.fill(child: _AmbientBackground(controller: _controller)),

            SafeArea(
              child: Column(
                children: [
                  // Top bar: brand mark + a "Skip" affordance (hidden on the last
                  // page, where the primary CTA already finishes the tour).
                  _ChromeReveal(
                    animation: _intro,
                    dy: -14,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(20.w, 8.h, 12.w, 0),
                      child: Row(
                        children: [
                          _BrandMark(),
                          const Spacer(),
                          AnimatedOpacity(
                            duration: const Duration(milliseconds: 200),
                            opacity: _isLast ? 0 : 1,
                            child: TextButton(
                              onPressed: _isLast ? null : _finish,
                              style: TextButton.styleFrom(
                                foregroundColor: colors.onSurfaceVariant,
                              ),
                              child: Text(
                                'Skip',
                                style: textTheme.labelLarge?.copyWith(
                                  color: colors.onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  Expanded(
                    child: PageView.builder(
                      controller: _controller,
                      onPageChanged: _onPageChanged,
                      itemCount: _pages.length,
                      itemBuilder: (context, i) => _OnboardingPageView(
                        data: _pages[i],
                        index: i,
                        controller: _controller,
                        active: _page == i,
                      ),
                    ),
                  ),

                  // Bottom controls: page indicator + primary CTA + sign-in link.
                  _ChromeReveal(
                    animation: _intro,
                    dy: 22,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(24.w, 8.h, 24.w, 12.h),
                      child: Column(
                        children: [
                          _PageIndicator(count: _pages.length, current: _page),
                          SizedBox(height: 28.h),
                          _CtaGlow(
                            animation: _ctaGlow,
                            active: _isLast && !_reduceMotion,
                            color: colors.primary,
                            child: CustomButton(
                              text: _isLast ? 'Get Started' : 'Next',
                              onPressed: _next,
                            ),
                          ),
                          SizedBox(height: 4.h),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'Already have an account?',
                                style: textTheme.bodyMedium?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              TextButton(
                                onPressed: _finish,
                                child: const Text('Log in'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // A one-shot confetti burst layered over everything, fired the
            // first time the learner reaches the final page. Purely decorative,
            // so it never intercepts taps.
            Positioned.fill(
              child: IgnorePointer(child: _Celebration(animation: _celebrate)),
            ),
          ],
        ),
      ),
    );
  }
}

/// A one-shot fade + slide used to ease the fixed chrome (top bar, bottom
/// controls) into place on first launch. Driven by a shared controller so the
/// two edges arrive together; collapses to a no-op once fully revealed.
class _ChromeReveal extends StatelessWidget {
  const _ChromeReveal({
    required this.animation,
    required this.child,
    required this.dy,
  });

  final Animation<double> animation;
  final Widget child;

  /// Start offset (logical px) the child rises/drops from — negative slides
  /// down from above, positive up from below.
  final double dy;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final e = Curves.easeOutCubic.transform(animation.value);
        if (e >= 0.999) return child!;
        return Opacity(
          opacity: e,
          child: Transform.translate(
            offset: Offset(0, dy * (1 - e)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

/// A single page: the living illustration (given the lion's share of the
/// space), followed by a title and supporting copy. Scrolls if the viewport is
/// short.
///
/// The copy doesn't just appear with the page — it *choreographs*. When the
/// page settles into focus, the title rises and fades in first, then the body a
/// beat later (a staggered reveal that reads as intentional rather than a hard
/// cut). While the pager is dragged, the text block also parallaxes and dims,
/// so the page feels like layered depth, not a flat slide. The illustration
/// runs its own richer motion via [AnimatedOnboardingIllustration].
class _OnboardingPageView extends StatefulWidget {
  const _OnboardingPageView({
    required this.data,
    required this.index,
    required this.controller,
    required this.active,
  });

  final _OnboardingPageData data;
  final int index;
  final PageController controller;
  final bool active;

  @override
  State<_OnboardingPageView> createState() => _OnboardingPageViewState();
}

class _OnboardingPageViewState extends State<_OnboardingPageView>
    with SingleTickerProviderStateMixin {
  /// One-shot staggered reveal for the copy, fired when the page first settles
  /// into focus (matched to the illustration's own entrance).
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 820),
  );

  bool _entered = false;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    if (widget.active) _revealSoon();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_reduceMotion) {
      _reveal.value = 1;
      _entered = true;
    }
  }

  @override
  void didUpdateWidget(_OnboardingPageView old) {
    super.didUpdateWidget(old);
    if (widget.active && !_entered) _revealSoon();
  }

  /// Defers the reveal to the next frame so it begins after the swipe that
  /// brought this page into focus has settled.
  void _revealSoon() {
    _entered = true;
    if (_reduceMotion) {
      _reveal.value = 1;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _reveal.forward(from: 0);
    });
  }

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  /// This page's live distance from centre, in pages (0 = centred). Drives the
  /// text parallax + off-centre dimming.
  double get _pageDelta {
    final c = widget.controller;
    if (!c.hasClients || !c.position.hasContentDimensions) return 0;
    final page = c.page ?? c.initialPage.toDouble();
    return page - widget.index;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = context.textTheme;

    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      padding: EdgeInsets.symmetric(horizontal: 28.w),
      child: Column(
        children: [
          SizedBox(height: 8.h),
          SizedBox(
            height: 288.h,
            child: AnimatedOnboardingIllustration(
              asset: widget.data.asset,
              index: widget.index,
              controller: widget.controller,
              active: widget.active,
            ),
          ),
          SizedBox(height: 32.h),
          AnimatedBuilder(
            animation: Listenable.merge([_reveal, widget.controller]),
            builder: (context, _) {
              final delta = _pageDelta.clamp(-1.0, 1.0);
              final absDelta = delta.abs();
              // Copy lags the page slightly and dims as it leaves centre.
              final parallax = delta * 26;
              final carousel = (1 - absDelta * 0.7).clamp(0.0, 1.0);

              return Transform.translate(
                offset: Offset(parallax, 0),
                child: Opacity(
                  opacity: carousel,
                  child: Column(
                    children: [
                      _Staggered(
                        value: _reveal.value,
                        begin: 0.0,
                        end: 0.58,
                        rise: 26,
                        child: Text(
                          widget.data.title,
                          textAlign: TextAlign.center,
                          style: textTheme.headlineMedium?.copyWith(
                            color: colors.onSurface,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.6,
                            height: 1.15,
                            fontSize: 23.sp,
                          ),
                        ),
                      ),
                      SizedBox(height: 14.h),
                      _Staggered(
                        value: _reveal.value,
                        begin: 0.22,
                        end: 0.85,
                        rise: 20,
                        child: Text(
                          widget.data.body,
                          textAlign: TextAlign.center,
                          style: textTheme.bodyLarge?.copyWith(
                            color: colors.onSurfaceVariant,
                            height: 1.5,
                            fontSize: 15.sp,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Fades + rises [child] over a sub-interval `[begin, end]` of a 0..1 reveal
/// value, so a column of these plays as a stagger from one shared controller.
class _Staggered extends StatelessWidget {
  const _Staggered({
    required this.value,
    required this.begin,
    required this.end,
    required this.rise,
    required this.child,
  });

  final double value;
  final double begin;
  final double end;

  /// How far (logical px) the child travels up into place.
  final double rise;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final raw = ((value - begin) / (end - begin)).clamp(0.0, 1.0);
    final t = Curves.easeOutCubic.transform(raw);
    if (t >= 0.999) return child;
    return Opacity(
      opacity: t,
      child: Transform.translate(
        offset: Offset(0, (1 - t) * rise),
        child: child,
      ),
    );
  }
}

/// Animated pill indicator — the active page stretches into a pink pill.
class _PageIndicator extends StatelessWidget {
  const _PageIndicator({required this.count, required this.current});

  final int count;
  final int current;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i != 0) SizedBox(width: 7.w),
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
            height: 7.h,
            width: i == current ? 24.w : 7.w,
            decoration: BoxDecoration(
              color: i == current
                  ? colors.primary
                  : colors.outlineVariant.withValues(alpha: 0.8),
              borderRadius: BorderRadius.circular(100.r),
            ),
          ),
        ],
      ],
    );
  }
}

/// A compact "Linking Dreams" wordmark for the onboarding top bar.
class _BrandMark extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: 30.w,
          width: 30.w,
          decoration: BoxDecoration(
            color: colors.primary,
            borderRadius: BorderRadius.circular(9.r),
          ),
          child: Icon(
            Icons.translate_rounded,
            color: colors.onPrimary,
            size: 17.sp,
          ),
        ),
        SizedBox(width: 9.w),
        Text(
          AppConstants.appName,
          style: context.textTheme.titleMedium?.copyWith(
            color: colors.onSurface,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
      ],
    );
  }
}

class _OnboardingPageData {
  const _OnboardingPageData({
    required this.asset,
    required this.title,
    required this.body,
  });

  final String asset;
  final String title;
  final String body;
}

/// A living, page-reactive colour wash behind the whole tour.
///
/// Two soft radial glows — one high (behind the illustration), one low —
/// continuously re-tint as the pager scrolls, easing through each scene's
/// signature accent (teal → pink → gold). The glows also drift apart slightly
/// with the swipe, so the background reads as gentle, layered depth rather than
/// a flat fill. It listens straight to the [PageController], so the colour
/// tracks the finger in real time.
class _AmbientBackground extends StatelessWidget {
  const _AmbientBackground({required this.controller});

  final PageController controller;

  /// Per-scene atmosphere tints, matched to each illustration's accent colour.
  static const _tints = [
    Color(0xFF14B8A6), // languages — teal
    Color(0xFFE91E64), // mentors — pink
    Color(0xFFF5A623), // progress — gold
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkTheme;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          var page = 0.0;
          if (controller.hasClients &&
              controller.position.hasContentDimensions) {
            page = controller.page ?? controller.initialPage.toDouble();
          }
          return CustomPaint(
            painter: _AmbientBackgroundPainter(
              page: page,
              tints: _tints,
              isDark: isDark,
            ),
            size: Size.infinite,
          );
        },
      ),
    );
  }
}

class _AmbientBackgroundPainter extends CustomPainter {
  _AmbientBackgroundPainter({
    required this.page,
    required this.tints,
    required this.isDark,
  });

  final double page;
  final List<Color> tints;
  final bool isDark;

  Color _tintAt(double p) {
    final lo = p.floor().clamp(0, tints.length - 1);
    final hi = p.ceil().clamp(0, tints.length - 1);
    return Color.lerp(tints[lo], tints[hi], p - p.floorToDouble())!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final tint = _tintAt(page);
    // Fractional swipe offset in ~[-0.5, 0.5] — parallaxes the two glows apart.
    final frac = page - page.roundToDouble();

    // Primary wash — a broad glow up behind the illustration.
    final top = Offset(size.width * (0.5 - frac * 0.12), size.height * 0.22);
    final topR = size.width * 0.95;
    canvas.drawCircle(
      top,
      topR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            tint.withValues(alpha: isDark ? 0.24 : 0.16),
            tint.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: top, radius: topR)),
    );

    // Secondary wash — a fainter glow low on the screen, drifting the other way.
    final bot = Offset(size.width * (0.5 + frac * 0.35), size.height * 0.92);
    final botR = size.width * 0.7;
    canvas.drawCircle(
      bot,
      botR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            tint.withValues(alpha: isDark ? 0.14 : 0.09),
            tint.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: bot, radius: botR)),
    );
  }

  @override
  bool shouldRepaint(_AmbientBackgroundPainter old) =>
      old.page != page || old.isDark != isDark;
}

/// A soft, breathing glow placed behind the primary CTA. It draws nothing until
/// [active] — so it quietly draws the eye to "Get Started" on the final page
/// without competing for attention earlier in the tour. The glow itself never
/// intercepts touches; the [child] button sits on top.
class _CtaGlow extends StatelessWidget {
  const _CtaGlow({
    required this.animation,
    required this.active,
    required this.color,
    required this.child,
  });

  final Animation<double> animation;
  final bool active;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final breathe = Curves.easeInOut.transform(animation.value);
        return Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 400),
                  opacity: active ? 1 : 0,
                  child: Container(
                    margin: EdgeInsets.symmetric(horizontal: 10.w),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16.r),
                      boxShadow: [
                        BoxShadow(
                          color: color.withValues(alpha: 0.5),
                          blurRadius: 20 + 16 * breathe,
                          spreadRadius: 1 + 3 * breathe,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            child!,
          ],
        );
      },
      child: child,
    );
  }
}

/// One piece of confetti, launched in a fan from the burst origin.
class _Confetto {
  const _Confetto({
    required this.angle,
    required this.speed,
    required this.color,
    required this.spin,
    required this.size,
    required this.rect,
  });

  /// Launch direction (radians); the burst fans upward and outward.
  final double angle;

  /// Initial speed, in canvas px over the full 0..1 flight.
  final double speed;
  final Color color;

  /// Rotation rate (turns over the flight), for a fluttering tumble.
  final double spin;
  final double size;

  /// Rectangular sliver vs round dot — a little shape variety.
  final bool rect;
}

/// A one-shot confetti burst driven by a 0..1 controller. The pieces launch in
/// a fan from just above the CTA, arc up under initial velocity, then fall under
/// gravity — tumbling and fading as they go. Deterministic (fixed seed) so it
/// looks identical every run and needs no random source at paint time.
class _Celebration extends StatelessWidget {
  const _Celebration({required this.animation});

  final Animation<double> animation;

  static const _palette = [
    Color(0xFFE91E64),
    Color(0xFFFF6F9C),
    Color(0xFF14B8A6),
    Color(0xFFF5A623),
    Color(0xFFFFD166),
    Color(0xFF5B6BF0),
  ];

  static final List<_Confetto> _pieces = _build();

  static List<_Confetto> _build() {
    final rnd = math.Random(7);
    return List.generate(46, (i) {
      // Fan from straight up (−90°) out to the sides, biased upward.
      final spread = (rnd.nextDouble() - 0.5) * math.pi * 1.15;
      return _Confetto(
        angle: -math.pi / 2 + spread,
        speed: 320 + rnd.nextDouble() * 460,
        color: _palette[i % _palette.length],
        spin: (rnd.nextBool() ? 1 : -1) * (1.5 + rnd.nextDouble() * 3),
        size: 6 + rnd.nextDouble() * 7,
        rect: rnd.nextBool(),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          if (animation.value <= 0 || animation.value >= 1) {
            return const SizedBox.expand();
          }
          return CustomPaint(
            painter: _CelebrationPainter(t: animation.value, pieces: _pieces),
            size: Size.infinite,
          );
        },
      ),
    );
  }
}

class _CelebrationPainter extends CustomPainter {
  _CelebrationPainter({required this.t, required this.pieces});

  final double t;
  final List<_Confetto> pieces;

  @override
  void paint(Canvas canvas, Size size) {
    // Burst origin: just above the bottom controls, centred.
    final origin = Offset(size.width * 0.5, size.height * 0.82);
    const gravity = 900.0; // px over the full flight
    // Decelerate the launch (ease-out) so pieces spray fast then hang.
    final launch = Curves.easeOutCubic.transform(t);
    // Fade out over the final third of the flight.
    final fade = (1 - ((t - 0.65) / 0.35)).clamp(0.0, 1.0);

    for (final c in pieces) {
      final dx = math.cos(c.angle) * c.speed * launch;
      final dy = math.sin(c.angle) * c.speed * launch + 0.5 * gravity * t * t;
      final pos = origin + Offset(dx, dy);
      if (pos.dy > size.height + 40) continue;

      final paint = Paint()..color = c.color.withValues(alpha: fade);
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(c.spin * t * 2 * math.pi);
      if (c.rect) {
        // A fluttering sliver — squashed vertically as it "tumbles".
        final h =
            c.size * (0.4 + 0.6 * (0.5 + 0.5 * math.sin(t * 12 + c.spin)));
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: c.size, height: h),
            const Radius.circular(1.5),
          ),
          paint,
        );
      } else {
        canvas.drawCircle(Offset.zero, c.size * 0.42, paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_CelebrationPainter old) => old.t != t;
}
