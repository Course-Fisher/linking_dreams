import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Brings a static onboarding illustration to life.
///
/// The hand-crafted SVG is rendered **exactly** as designed (so it never
/// distorts), and rich, tasteful motion is layered *around and over* it inside
/// a shared 400×340 canvas — the same coordinate space as the SVG's viewBox, so
/// every glint, pulse and orbit lines up perfectly with the artwork.
///
/// Three kinds of motion combine into something that reads as premium rather
/// than busy:
///
/// * **Entrance** — when the page becomes active the scene springs in (scale +
///   rise + fade with a gentle overshoot); the ambient accents then fade in,
///   staggered, once it has settled.
/// * **Ambient** — a perpetual, barely-there "breathing" float + micro-rotation,
///   a halo that pulses, drifting bokeh particles, twinkling star glints, pulse
///   rings on the interactive hot-spots, and (page one) a comet orbiting the
///   globe along its dashed ring.
/// * **Parallax** — as the pager is dragged, background and foreground layers
///   move at different rates for depth, and off-centre pages scale/fade back.
///
/// Honours the platform "reduce motion" accessibility setting: when it's on the
/// illustration is shown fully settled and still.
class AnimatedOnboardingIllustration extends StatefulWidget {
  const AnimatedOnboardingIllustration({
    super.key,
    required this.asset,
    required this.index,
    required this.controller,
    required this.active,
  });

  /// The illustration asset (an SVG authored on a 400×340 viewBox).
  final String asset;

  /// This page's position in the pager — used for parallax and to pick the
  /// per-scene choreography from [_SceneFx.forIndex].
  final int index;

  /// The pager controller, listened to for the live scroll offset (parallax).
  final PageController controller;

  /// Whether this is the currently centred page. Flipping to `true` triggers
  /// the entrance animation (once per lifetime).
  final bool active;

  @override
  State<AnimatedOnboardingIllustration> createState() =>
      _AnimatedOnboardingIllustrationState();
}

class _AnimatedOnboardingIllustrationState
    extends State<AnimatedOnboardingIllustration>
    with TickerProviderStateMixin {
  /// The endless, organic loop that drives every perpetual effect.
  late final AnimationController _ambient = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  );

  /// The one-shot reveal, forwarded when the page first becomes active.
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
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
      _ambient.stop();
      _entrance.value = 1;
      _entered = true;
    } else {
      if (!_ambient.isAnimating) _ambient.repeat();
      if (_entered && !_entrance.isAnimating && _entrance.value == 0) {
        _entrance.forward();
      }
    }
  }

  @override
  void didUpdateWidget(AnimatedOnboardingIllustration oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_entered) _revealSoon();
  }

  /// Kicks off the entrance on the next frame, so the pager has settled and the
  /// reveal reads cleanly rather than fighting the swipe that caused it.
  void _revealSoon() {
    _entered = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_reduceMotion) {
        _entrance.value = 1;
      } else {
        _entrance.forward(from: 0);
      }
    });
  }

  @override
  void dispose() {
    _ambient.dispose();
    _entrance.dispose();
    super.dispose();
  }

  /// This page's live distance from centre, in pages (0 = centred). Positive
  /// while swiping toward the next page. Guarded for the pre-layout frame.
  double get _pageDelta {
    if (!widget.controller.hasClients ||
        widget.controller.position.hasContentDimensions == false) {
      return 0;
    }
    final page =
        widget.controller.page ?? widget.controller.initialPage.toDouble();
    return page - widget.index;
  }

  @override
  Widget build(BuildContext context) {
    final fx = _SceneFx.forIndex(widget.index);
    final layers = _SceneLayers.forIndex(widget.index);

    // Reduce motion: present the original, fully-composed illustration, still.
    if (_reduceMotion) {
      return FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: _kCanvas.width,
          height: _kCanvas.height,
          child: SvgPicture.asset(
            widget.asset,
            width: _kCanvas.width,
            height: _kCanvas.height,
            fit: BoxFit.contain,
          ),
        ),
      );
    }

    // The whole scene lives on a fixed 400×340 logical canvas so painter maths
    // matches the SVG's own coordinates; FittedBox then scales it to the slot.
    return FittedBox(
      fit: BoxFit.contain,
      child: SizedBox(
        width: _kCanvas.width,
        height: _kCanvas.height,
        child: AnimatedBuilder(
          // Rebuild on both the endless loop and live scroll (parallax).
          animation: Listenable.merge([_ambient, _entrance, widget.controller]),
          builder: (context, _) {
            final t = _ambient.value; // 0..1 loop phase
            final e = _entrance.value; // 0..1 reveal
            final delta = _pageDelta.clamp(-1.5, 1.5);
            final absDelta = delta.abs();

            // Curved reveal channels.
            final eFade = Curves.easeOutCubic.transform(e.clamp(0.0, 1.0));
            final eRise = Curves.easeOutCubic.transform(e.clamp(0.0, 1.0));
            final ePop = Curves.easeOutBack.transform(e.clamp(0.0, 1.0));

            // Perpetual breathing (paused under reduce-motion → t stays put).
            final tau = t * 2 * math.pi;
            final bob = math.sin(tau) * 4.0;
            final rot = math.sin(tau + 0.6) * 0.012;

            // Premium carousel feel: off-centre pages sink back and dim.
            final carouselScale = 1 - absDelta * 0.06;
            final carouselFade = (1 - absDelta * 0.4).clamp(0.0, 1.0);

            final sceneOpacity = (eFade * carouselFade).clamp(0.0, 1.0);
            final sceneScale = (0.9 + 0.1 * ePop) * carouselScale;
            final sceneDy = bob + (1 - eRise) * 26;

            return Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                // ── Behind the art: halo glow, bokeh particles, orbit comet.
                Positioned.fill(
                  child: Transform.translate(
                    // Background lags the swipe for depth.
                    offset: Offset(delta * 34, 0),
                    child: CustomPaint(
                      painter: _AmbientBackdropPainter(
                        t: t,
                        reveal: eFade,
                        fx: fx,
                      ),
                    ),
                  ),
                ),

                // ── The illustration: a static base with its icons and inner
                //    components animated as independent, pivoted layers on top.
                Transform.translate(
                  offset: Offset(delta * -10, sceneDy),
                  child: Transform.rotate(
                    angle: rot,
                    child: Transform.scale(
                      scale: sceneScale,
                      child: _maybeFade(
                        sceneOpacity,
                        SizedBox(
                          width: _kCanvas.width,
                          height: _kCanvas.height,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              SvgPicture.asset(
                                layers.base,
                                width: _kCanvas.width,
                                height: _kCanvas.height,
                                fit: BoxFit.contain,
                              ),
                              for (final part in layers.parts)
                                _buildPart(part, t, e, delta),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // ── Over the art: twinkles + pulse rings on the hot-spots.
                Positioned.fill(
                  child: Transform.translate(
                    offset: Offset(delta * -18, sceneDy * 0.6),
                    child: CustomPaint(
                      painter: _AmbientForegroundPainter(
                        t: t,
                        // Accents trail the illustration's reveal.
                        reveal: Curves.easeOut.transform(
                          ((e - 0.35) / 0.65).clamp(0.0, 1.0),
                        ),
                        fade: carouselFade,
                        fx: fx,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Renders one internal component as its own animated layer: a staggered
  /// spring / grow entrance, then a perpetual idle (float, sway, breathe or
  /// blink), pivoted so it moves like a real object rather than a sliding
  /// sprite. Each part is a full-canvas SVG, so its transform is expressed
  /// directly in the artwork's own 400×340 coordinates.
  Widget _buildPart(_Part p, double t, double e, double delta) {
    final tau = t * 2 * math.pi;
    final carouselFade = (1 - delta.abs() * 0.4).clamp(0.0, 1.0);

    // This part's slice of the reveal — settle drives fade + idle gating, popT
    // adds the springy overshoot for the entrance.
    final raw = _seg(e, p.delay, math.min(1.0, p.delay + 0.55));
    final settle = Curves.easeOut.transform(raw);
    final popT = Curves.easeOutBack.transform(raw);

    var opacity = settle * carouselFade;
    if (p.blink) {
      opacity *= 0.4 + 0.6 * (0.5 + 0.5 * math.sin(tau * 2 + p.floatPhase * 6));
    }
    if (opacity <= 0.01) return const SizedBox.shrink();

    final wave = math.sin(tau + p.floatPhase * 2 * math.pi);
    final m = Matrix4.identity()
      ..translateByDouble(
        p.parallax * delta + p.dropFrom.dx * (1 - settle),
        p.dropFrom.dy * (1 - settle) + wave * p.floatAmp * settle,
        0.0,
        1.0,
      );

    if (p.grow) {
      // Rise out of the baseline (chart bars springing up from zero height).
      final baseline = p.baselineY ?? _kCanvas.height;
      final gy = (popT * (1 + p.pulseAmp * math.sin(tau) * settle)).clamp(
        0.0,
        1.4,
      );
      m
        ..translateByDouble(0.0, baseline, 0.0, 1.0)
        ..scaleByDouble(1.0, gy, 1.0, 1.0)
        ..translateByDouble(0.0, -baseline, 0.0, 1.0);
    } else {
      final sway = p.swayDeg * math.pi / 180 * wave * settle;
      final scale =
          (p.pop ? 0.5 + 0.5 * popT : 1.0) *
          (1 + p.pulseAmp * math.sin(tau * 1.5) * settle);
      m
        ..translateByDouble(p.pivot.dx, p.pivot.dy, 0.0, 1.0)
        ..rotateZ(sway)
        ..scaleByDouble(scale, scale, scale, 1.0)
        ..translateByDouble(-p.pivot.dx, -p.pivot.dy, 0.0, 1.0);
    }

    return Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: Transform(
        transform: m,
        child: SvgPicture.asset(
          p.asset,
          width: _kCanvas.width,
          height: _kCanvas.height,
          fit: BoxFit.contain,
        ),
      ),
    );
  }

  /// Wraps [child] in an [Opacity] only when it would actually dim — avoids a
  /// per-frame `saveLayer` once the scene has fully settled.
  Widget _maybeFade(double opacity, Widget child) {
    if (opacity >= 0.999) return child;
    return Opacity(opacity: opacity, child: child);
  }
}

const Size _kCanvas = Size(400, 340);

/// Maps a 0..1 [v] onto the sub-window `[a, b]`, clamped — used to stagger each
/// part's entrance within the shared reveal.
double _seg(double v, double a, double b) =>
    ((v - a) / (b - a)).clamp(0.0, 1.0);

// ─────────────────────────────────────────────────────────────────────────────
// Per-scene component layers
// ─────────────────────────────────────────────────────────────────────────────

/// One animatable component of an illustration, rendered as a full-canvas SVG
/// layer and moved with a pivoted transform so rotation/scale feel natural
/// rather than like a sprite sliding around.
class _Part {
  const _Part(
    this.asset, {
    this.pivot = const Offset(200, 170),
    this.delay = 0.0,
    this.pop = true,
    this.grow = false,
    this.blink = false,
    this.baselineY,
    this.dropFrom = Offset.zero,
    this.floatAmp = 0.0,
    this.floatPhase = 0.0,
    this.swayDeg = 0.0,
    this.pulseAmp = 0.0,
    this.parallax = 0.0,
  });

  /// Full-canvas SVG holding only this component (positioned in artwork coords).
  final String asset;

  /// Canvas-space anchor for scale + rotation.
  final Offset pivot;

  /// Entrance stagger, as a fraction of the shared reveal.
  final double delay;

  /// Spring scale-in with overshoot (the default entrance).
  final bool pop;

  /// Scale up from [baselineY] instead of popping — chart bars rising.
  final bool grow;

  /// Idle opacity pulse (the "LIVE" recording dot).
  final bool blink;

  /// Baseline the [grow] entrance rises from.
  final double? baselineY;

  /// Entrance offset — e.g. dropping in from above.
  final Offset dropFrom;

  /// Perpetual vertical bob amplitude, in canvas px.
  final double floatAmp;

  /// 0..1 phase so parts drift out of sync with one another.
  final double floatPhase;

  /// Perpetual rotation amplitude, in degrees.
  final double swayDeg;

  /// Perpetual scale "breathing".
  final double pulseAmp;

  /// Extra horizontal drift with the swipe, for layered depth.
  final double parallax;
}

/// The static base plus the per-component animated layers for one illustration.
class _SceneLayers {
  const _SceneLayers({required this.base, required this.parts});

  final String base;
  final List<_Part> parts;

  static const _dir = 'assets/onboarding';

  static final List<_SceneLayers> _all = [
    _languages(),
    _mentors(),
    _progress(),
  ];

  static _SceneLayers forIndex(int index) =>
      _all[index.clamp(0, _all.length - 1)];

  /// Page 1 — four speech bubbles pop in and float independently around the globe.
  static _SceneLayers _languages() => const _SceneLayers(
    base: '$_dir/languages_base.svg',
    parts: [
      _Part(
        '$_dir/languages_b1.svg',
        pivot: Offset(80, 80),
        delay: 0.12,
        floatAmp: 5,
        floatPhase: 0.0,
        swayDeg: 2.5,
        parallax: 20,
      ),
      _Part(
        '$_dir/languages_b2.svg',
        pivot: Offset(307, 68),
        delay: 0.24,
        floatAmp: 6,
        floatPhase: 0.30,
        swayDeg: -2.5,
        parallax: 30,
      ),
      _Part(
        '$_dir/languages_b3.svg',
        pivot: Offset(72, 232),
        delay: 0.36,
        floatAmp: 5,
        floatPhase: 0.55,
        swayDeg: 2.0,
        parallax: 24,
      ),
      _Part(
        '$_dir/languages_b4.svg',
        pivot: Offset(309, 236),
        delay: 0.48,
        floatAmp: 6,
        floatPhase: 0.80,
        swayDeg: -2.0,
        parallax: 34,
      ),
    ],
  );

  /// Page 2 — the LIVE dot blinks, the cap swings in, chat floats, play breathes.
  static _SceneLayers _mentors() => const _SceneLayers(
    base: '$_dir/mentors_base.svg',
    parts: [
      _Part(
        '$_dir/mentors_live.svg',
        pivot: Offset(90, 92),
        delay: 0.10,
        pop: false,
        blink: true,
      ),
      _Part(
        '$_dir/mentors_cap.svg',
        pivot: Offset(310, 74),
        delay: 0.20,
        dropFrom: Offset(0, -20),
        floatAmp: 5,
        floatPhase: 0.10,
        swayDeg: 6,
        parallax: 16,
      ),
      _Part(
        '$_dir/mentors_chat.svg',
        pivot: Offset(330, 234),
        delay: 0.34,
        floatAmp: 6,
        floatPhase: 0.50,
        swayDeg: 3,
        parallax: 22,
      ),
      _Part(
        '$_dir/mentors_play.svg',
        pivot: Offset(184, 252),
        delay: 0.46,
        pulseAmp: 0.06,
      ),
    ],
  );

  /// Page 3 — the chart bars grow from their baseline, the medal swings, check pops.
  static _SceneLayers _progress() => const _SceneLayers(
    base: '$_dir/progress_base.svg',
    parts: [
      _Part(
        '$_dir/progress_bars.svg',
        pop: false,
        grow: true,
        baselineY: 266,
        delay: 0.18,
        pulseAmp: 0.03,
      ),
      _Part(
        '$_dir/progress_medal.svg',
        pivot: Offset(260, 152),
        delay: 0.34,
        floatAmp: 3,
        floatPhase: 0.20,
        swayDeg: 4,
        parallax: 12,
      ),
      _Part(
        '$_dir/progress_check.svg',
        pivot: Offset(308, 90),
        delay: 0.50,
        floatAmp: 3,
        floatPhase: 0.35,
        parallax: 10,
      ),
    ],
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Per-scene choreography
// ─────────────────────────────────────────────────────────────────────────────

/// Brand palette, matched to the colours baked into the SVGs so the animated
/// accents feel native to the artwork (and stay correct in dark mode, where the
/// pastel illustrations keep their light look).
class _Brand {
  static const pink = Color(0xFFE91E64);
  static const pinkSoft = Color(0xFFFF6F9C);
  static const teal = Color(0xFF14B8A6);
  static const gold = Color(0xFFF5A623);
  static const goldSoft = Color(0xFFFFD166);
}

/// A twinkling 4-point star glint anchored to the artwork.
class _Sparkle {
  const _Sparkle(this.pos, this.size, this.color, this.phase);
  final Offset pos;
  final double size;
  final Color color;

  /// Offsets each glint's twinkle so they don't blink in unison.
  final double phase;
}

/// An expanding, fading ring that draws attention to an interactive hot-spot.
class _Pulse {
  const _Pulse(this.center, this.baseRadius, this.color, this.phase);
  final Offset center;
  final double baseRadius;
  final Color color;
  final double phase;
}

/// A soft drifting bokeh dot in the backdrop.
class _Particle {
  const _Particle(this.pos, this.radius, this.color, this.phase, this.drift);
  final Offset pos;
  final double radius;
  final Color color;
  final double phase;

  /// Vertical travel over one loop, in canvas units.
  final double drift;
}

/// The full set of ambient effects for one onboarding page.
class _SceneFx {
  const _SceneFx({
    required this.haloCenter,
    required this.haloColor,
    required this.particles,
    required this.sparkles,
    required this.pulses,
    this.orbitCenter,
    this.orbitRadius = 0,
    this.orbitColor = _Brand.pink,
  });

  final Offset haloCenter;
  final Color haloColor;
  final List<_Particle> particles;
  final List<_Sparkle> sparkles;
  final List<_Pulse> pulses;

  /// Optional comet orbiting a point (used by the globe scene).
  final Offset? orbitCenter;
  final double orbitRadius;
  final Color orbitColor;

  static final List<_SceneFx> _scenes = [_languages(), _mentors(), _progress()];

  static _SceneFx forIndex(int index) =>
      _scenes[index.clamp(0, _scenes.length - 1)];

  // A small, deterministic bokeh field around a focal point.
  static List<_Particle> _bokeh(Offset focus, Color a, Color b) {
    final seeds = <_Particle>[];
    final rnd = math.Random(focus.dx.round() * 31 + focus.dy.round());
    for (var i = 0; i < 15; i++) {
      final angle = rnd.nextDouble() * 2 * math.pi;
      final dist = 70 + rnd.nextDouble() * 150;
      final pos = Offset(
        (focus.dx + math.cos(angle) * dist).clamp(16.0, 384.0),
        (focus.dy + math.sin(angle) * dist * 0.8).clamp(16.0, 324.0),
      );
      seeds.add(
        _Particle(
          pos,
          2.0 + rnd.nextDouble() * 4.5,
          i.isEven ? a : b,
          rnd.nextDouble(),
          (i.isEven ? 1 : -1) * (8 + rnd.nextDouble() * 16),
        ),
      );
    }
    return seeds;
  }

  /// Page 1 — a rotating globe ringed with speech bubbles.
  static _SceneFx _languages() => _SceneFx(
    haloCenter: const Offset(200, 180),
    haloColor: _Brand.teal,
    orbitCenter: const Offset(200, 180),
    orbitRadius: 122,
    orbitColor: _Brand.pink,
    particles: _bokeh(const Offset(200, 180), _Brand.pinkSoft, _Brand.teal),
    sparkles: const [
      _Sparkle(Offset(36, 60), 9, _Brand.pink, 0.0),
      _Sparkle(Offset(360, 50), 8, _Brand.gold, 0.35),
      _Sparkle(Offset(30, 210), 7, _Brand.teal, 0.62),
      _Sparkle(Offset(362, 262), 9, Color(0xFF5B6BF0), 0.85),
      _Sparkle(Offset(244, 128), 6, _Brand.pink, 0.5),
    ],
    pulses: const [],
  );

  /// Page 2 — a live-class screen with a mentor on video.
  static _SceneFx _mentors() => _SceneFx(
    haloCenter: const Offset(184, 158),
    haloColor: _Brand.pink,
    particles: _bokeh(const Offset(184, 158), _Brand.pinkSoft, _Brand.teal),
    sparkles: const [
      _Sparkle(Offset(322, 56), 8, _Brand.gold, 0.15),
      _Sparkle(Offset(356, 232), 7, _Brand.teal, 0.55),
      _Sparkle(Offset(150, 78), 6, _Brand.pink, 0.8),
    ],
    pulses: const [
      // The "join / play" button breathes to invite the tap.
      _Pulse(Offset(184, 252), 26, _Brand.pink, 0.0),
      // The LIVE indicator dot.
      _Pulse(Offset(90, 92), 6, _Brand.pink, 0.5),
    ],
  );

  /// Page 3 — a certificate, medal and rising progress chart.
  static _SceneFx _progress() => _SceneFx(
    haloCenter: const Offset(200, 150),
    haloColor: _Brand.gold,
    particles: _bokeh(const Offset(200, 150), _Brand.goldSoft, _Brand.pinkSoft),
    sparkles: const [
      _Sparkle(Offset(96, 60), 9, _Brand.gold, 0.0),
      _Sparkle(Offset(262, 150), 7, Colors.white, 0.4),
      _Sparkle(Offset(300, 40), 6, _Brand.gold, 0.7),
    ],
    pulses: const [
      // The "certified" check badge.
      _Pulse(Offset(308, 90), 22, _Brand.teal, 0.0),
    ],
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Painters
// ─────────────────────────────────────────────────────────────────────────────

/// Draws everything *behind* the illustration: a breathing halo, drifting
/// bokeh, and (where configured) a comet tracing an orbit.
class _AmbientBackdropPainter extends CustomPainter {
  _AmbientBackdropPainter({
    required this.t,
    required this.reveal,
    required this.fx,
  });

  final double t;
  final double reveal;
  final _SceneFx fx;

  @override
  void paint(Canvas canvas, Size size) {
    if (reveal <= 0.01) return;
    final tau = t * 2 * math.pi;

    // ── Breathing halo behind the focal point.
    final haloScale = 1 + 0.07 * math.sin(tau);
    final haloRadius = 150.0 * haloScale;
    final haloPaint = Paint()
      ..shader =
          RadialGradient(
            colors: [
              fx.haloColor.withValues(alpha: 0.22 * reveal),
              fx.haloColor.withValues(alpha: 0.0),
            ],
          ).createShader(
            Rect.fromCircle(center: fx.haloCenter, radius: haloRadius),
          );
    canvas.drawCircle(fx.haloCenter, haloRadius, haloPaint);

    // ── Drifting bokeh particles.
    for (final p in fx.particles) {
      final local = (t + p.phase) % 1.0;
      final dy = math.sin(local * 2 * math.pi) * p.drift;
      final twinkle = 0.35 + 0.65 * (0.5 + 0.5 * math.sin(tau + p.phase * 6));
      final paint = Paint()
        ..color = p.color.withValues(alpha: 0.16 * twinkle * reveal)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
      canvas.drawCircle(p.pos.translate(0, dy), p.radius, paint);
    }

    // ── Comet orbiting the globe (page one), with a fading trail.
    final center = fx.orbitCenter;
    if (center != null && fx.orbitRadius > 0) {
      const trail = 6;
      for (var i = trail; i >= 0; i--) {
        final angle = tau - i * 0.12 - math.pi / 2;
        final pos = Offset(
          center.dx + math.cos(angle) * fx.orbitRadius,
          center.dy + math.sin(angle) * fx.orbitRadius,
        );
        final headward = 1 - i / trail; // 1 at the comet head
        final paint = Paint()
          ..color = fx.orbitColor.withValues(
            alpha: 0.9 * headward * headward * reveal,
          )
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, i == 0 ? 1 : 2);
        canvas.drawCircle(pos, 1.5 + 3.5 * headward, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_AmbientBackdropPainter old) =>
      old.t != t || old.reveal != reveal || old.fx != fx;
}

/// Draws everything *over* the illustration: twinkling star glints and pulse
/// rings on the interactive hot-spots.
class _AmbientForegroundPainter extends CustomPainter {
  _AmbientForegroundPainter({
    required this.t,
    required this.reveal,
    required this.fade,
    required this.fx,
  });

  final double t;
  final double reveal;
  final double fade;
  final _SceneFx fx;

  @override
  void paint(Canvas canvas, Size size) {
    if (reveal <= 0.01) return;
    final tau = t * 2 * math.pi;

    // ── Pulse rings — expand and fade outward from each hot-spot.
    for (final pulse in fx.pulses) {
      final phase = (t * 1.6 + pulse.phase) % 1.0;
      final r = pulse.baseRadius * (1 + phase * 0.9);
      final ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = pulse.color.withValues(
          alpha: (1 - phase) * 0.55 * reveal * fade,
        );
      canvas.drawCircle(pulse.center, r, ringPaint);

      // A soft second ring, half a beat behind, for a richer ripple.
      final phase2 = (phase + 0.5) % 1.0;
      final r2 = pulse.baseRadius * (1 + phase2 * 0.9);
      canvas.drawCircle(
        pulse.center,
        r2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = pulse.color.withValues(
            alpha: (1 - phase2) * 0.3 * reveal * fade,
          ),
      );
    }

    // ── Twinkling 4-point star glints.
    for (final s in fx.sparkles) {
      final tw = 0.5 + 0.5 * math.sin(tau * 1.3 + s.phase * 2 * math.pi);
      final scale = 0.45 + 0.55 * tw;
      final alpha = (0.35 + 0.65 * tw) * reveal * fade;
      _drawSparkle(
        canvas,
        s.pos,
        s.size * scale,
        s.color.withValues(alpha: alpha),
      );
    }
  }

  /// A crisp four-point star: two tapered spokes plus a bright core, with a
  /// faint bloom so it reads as light rather than a solid shape.
  void _drawSparkle(Canvas canvas, Offset c, double r, Color color) {
    final bloom = Paint()
      ..color = color.withValues(alpha: color.a * 0.35)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    canvas.drawCircle(c, r * 0.7, bloom);

    final arm = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round;
    final path = Path()
      // vertical spoke
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r * 0.16, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r * 0.16, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      // horizontal spoke
      ..moveTo(c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r * 0.16)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r * 0.16)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy);
    canvas.drawPath(path, arm..style = PaintingStyle.fill);
    canvas.drawCircle(c, r * 0.18, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_AmbientForegroundPainter old) =>
      old.t != t || old.reveal != reveal || old.fade != fade || old.fx != fx;
}
