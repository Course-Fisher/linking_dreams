import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:linking_dreams/core/index.dart';

/// A friendly, asset-free "learning" illustration for the top of the auth
/// screens — a soft branded backdrop (blobs, dotted grid, orbit arc) with a
/// floating lesson card and a few achievement chips composed on top.
///

/// Everything is drawn/composited from theme colours, so it needs no image
/// assets and adapts to light/dark automatically. Pink stays an accent.
class AuthHeroIllustration extends StatelessWidget {
  const AuthHeroIllustration({super.key, this.height});

  final double? height;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return SizedBox(
      // Null height => fill whatever the parent (e.g. an Expanded) gives it, so
      // the panel can stretch edge-to-edge and behind the status bar.
      height: height,
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              colors.primaryContainer.withValues(alpha: 0.24),
              colors.primaryContainer.withValues(alpha: 0.09),
              colors.surface,
            ],
            stops: const [0.0, 0.5, 1.0],
          ),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Full-bleed decorative backdrop — paints behind the status bar too.
            Positioned.fill(
              child: CustomPaint(
                painter: _HeroBackdropPainter(
                  blobA: colors.primary.withValues(alpha: 0.06),
                  blobB: colors.tertiary.withValues(alpha: 0.04),
                  dot: colors.onSurfaceVariant.withValues(alpha: 0.06),
                  arc: colors.onSurfaceVariant.withValues(alpha: 0.06),
                ),
              ),
            ),

            // Foreground composition: kept clear of the status bar / notch via
            // SafeArea, and grouped in a fixed-height block so it stays cohesive
            // however tall the panel stretches.
            Positioned.fill(
              child: SafeArea(
                bottom: false,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // Fit the composition to the panel: cap it when the panel is
                    // tall, shrink it (to a sensible floor) when the keyboard
                    // collapses the hero, so nothing clips.
                    final blockHeight = constraints.maxHeight.isFinite
                        ? constraints.maxHeight.clamp(158.0, 248.h)
                        : 248.h;
                    return Opacity(
                      // Ambient decoration only: the illustration sits far
                      // down the visual hierarchy, so it only whispers.
                      opacity: 0.6,
                      child: Center(
                        child: SizedBox(
                          height: blockHeight.toDouble(),
                          width: double.infinity,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              // A stack of course books, bottom-left of the scene.
                              const Align(
                                alignment: Alignment(-0.92, 0.98),
                                child: _BookStack(),
                              ),

                              // Central focal element: a course-lesson screen.
                              Align(
                                alignment: const Alignment(0.06, 0.06),
                                child: Transform.rotate(
                                  angle: -0.03,
                                  child: const _LessonCard(),
                                ),
                              ),

                              // A graduation cap perched over the lesson screen — the
                              // clearest "learning / LMS" signal in the scene.
                              const Align(
                                alignment: Alignment(-0.5, -0.98),
                                child: _GradCap(),
                              ),

                              // "Certificate earned" chip, top-right.
                              Align(
                                alignment: const Alignment(0.98, -0.78),
                                child: Transform.rotate(
                                  angle: 0.12,
                                  child: const _AchievementChip(
                                    icon: Icons.workspace_premium_rounded,
                                    label: 'Certified',
                                  ),
                                ),
                              ),

                              // Rating chip, bottom-right.
                              Align(
                                alignment: const Alignment(0.94, 0.92),
                                child: Transform.rotate(
                                  angle: -0.06,
                                  child: const _RatingChip(rating: '4.8'),
                                ),
                              ),

                              // Small quiz bubble, mid-left.
                              Align(
                                alignment: const Alignment(-0.98, -0.2),
                                child: _IconBubble(
                                  icon: Icons.task_alt_rounded,
                                  color: colors.onSurfaceVariant.withValues(
                                    alpha: 0.6,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LessonCard extends StatelessWidget {
  const _LessonCard();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = context.textTheme;

    return Container(
      width: 200.w,
      padding: EdgeInsets.all(15.w),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.5)),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              // Progress lives *around* the play button, so the card needs no
              // separate loading bar — the focal element carries it.
              const _ProgressRingPlay(value: 0.68),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Bar(
                      width: 78.w,
                      height: 8.h,
                      color: colors.onSurfaceVariant,
                    ),
                    SizedBox(height: 7.h),
                    _Bar(
                      width: 50.w,
                      height: 6.h,
                      color: colors.outlineVariant,
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: 16.h),
          Row(
            children: [
              Icon(
                Icons.schedule_rounded,
                size: 13.sp,
                color: colors.onSurfaceVariant,
              ),
              SizedBox(width: 4.w),
              Text(
                '12 min left',
                style: textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              // A tiny 'now playing' equalizer instead of a percentage readout.
              const _Equalizer(),
            ],
          ),
        ],
      ),
    );
  }
}

/// A thin progress ring wrapping a soft play button — the card's focal element,
/// so progress reads at a glance without a separate loading bar.
class _ProgressRingPlay extends StatelessWidget {
  const _ProgressRingPlay({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final size = 50.w;

    return SizedBox(
      height: size,
      width: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            height: size,
            width: size,
            child: CircularProgressIndicator(
              value: value,
              strokeWidth: 3.w,
              strokeCap: StrokeCap.round,
              backgroundColor: colors.outlineVariant.withValues(alpha: 0.5),
              valueColor: AlwaysStoppedAnimation(
                colors.primary.withValues(alpha: 0.45),
              ),
            ),
          ),
          Container(
            height: size - 15.w,
            width: size - 15.w,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.09),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.play_arrow_rounded,
              color: colors.primary.withValues(alpha: 0.6),
              size: 22.sp,
            ),
          ),
        ],
      ),
    );
  }
}

/// A small static equalizer — bars of varying height that read as 'playing now',
/// a livelier, less literal cue than a percentage.
class _Equalizer extends StatelessWidget {
  const _Equalizer();

  static const _heights = [7.0, 13.0, 9.0, 15.0, 8.0];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < _heights.length; i++) ...[
          if (i != 0) SizedBox(width: 3.w),
          Container(
            width: 3.w,
            height: _heights[i].h,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: i.isEven ? 0.25 : 0.4),
              borderRadius: BorderRadius.circular(100.r),
            ),
          ),
        ],
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.width, required this.height, required this.color});

  final double width;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(100.r),
      ),
    );
  }
}

class _AchievementChip extends StatelessWidget {
  const _AchievementChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 11.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(100.r),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16.sp, color: colors.primary.withValues(alpha: 0.6)),
          SizedBox(width: 6.w),
          Text(
            label,
            style: context.textTheme.labelMedium?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _RatingChip extends StatelessWidget {
  const _RatingChip({required this.rating});

  final String rating;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 11.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(100.r),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.star_rounded,
            size: 17.sp,
            color: const Color(0xFFF5A623).withValues(alpha: 0.7),
          ),
          SizedBox(width: 5.w),
          Text(
            rating,
            style: context.textTheme.labelMedium?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _IconBubble extends StatelessWidget {
  const _IconBubble({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      height: 40.w,
      width: 40.w,
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Icon(icon, size: 20.sp, color: color),
    );
  }
}

/// A flat graduation cap (mortarboard + tassel), drawn from theme colours so it
/// reads as the education/LMS motif without any image asset.
class _GradCap extends StatelessWidget {
  const _GradCap();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Transform.rotate(
      angle: -0.12,
      child: CustomPaint(
        size: Size(58.w, 44.w),
        painter: _GradCapPainter(
          board: colors.onSurfaceVariant,
          tassel: colors.primary.withValues(alpha: 0.55),
        ),
      ),
    );
  }
}

class _GradCapPainter extends CustomPainter {
  const _GradCapPainter({required this.board, required this.tassel});

  final Color board;
  final Color tassel;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final boardPaint = Paint()..color = board;

    // Head band beneath the mortarboard.
    final band = Path()
      ..moveTo(w * 0.30, h * 0.42)
      ..lineTo(w * 0.70, h * 0.42)
      ..lineTo(w * 0.64, h * 0.74)
      ..quadraticBezierTo(w * 0.5, h * 0.86, w * 0.36, h * 0.74)
      ..close();
    canvas.drawPath(band, Paint()..color = board.withValues(alpha: 0.82));

    // Mortarboard (a flat diamond).
    final mortar = Path()
      ..moveTo(w * 0.5, h * 0.08)
      ..lineTo(w * 0.98, h * 0.40)
      ..lineTo(w * 0.5, h * 0.72)
      ..lineTo(w * 0.02, h * 0.40)
      ..close();
    canvas.drawPath(mortar, boardPaint);

    // Centre button.
    canvas.drawCircle(Offset(w * 0.5, h * 0.40), 2.6, Paint()..color = tassel);

    // Tassel: from centre, out to the right edge, then hanging down.
    final tasselPath = Path()
      ..moveTo(w * 0.5, h * 0.40)
      ..lineTo(w * 0.9, h * 0.40)
      ..lineTo(w * 0.9, h * 0.78);
    canvas.drawPath(
      tasselPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = tassel,
    );
    canvas.drawCircle(Offset(w * 0.9, h * 0.82), 3, Paint()..color = tassel);
  }

  @override
  bool shouldRepaint(_GradCapPainter oldDelegate) =>
      oldDelegate.board != board || oldDelegate.tassel != tassel;
}

/// A small stack of course books — three offset, colour-coded spines.
class _BookStack extends StatelessWidget {
  const _BookStack();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Book(
          width: 54.w,
          color: colors.primary.withValues(alpha: 0.3),
          indent: 0,
        ),
        SizedBox(height: 3.h),
        _Book(
          width: 46.w,
          color: colors.onSurfaceVariant.withValues(alpha: 0.4),
          indent: 6.w,
        ),
        SizedBox(height: 3.h),
        _Book(
          width: 58.w,
          color: colors.onSurfaceVariant.withValues(alpha: 0.55),
          indent: 2.w,
        ),
      ],
    );
  }
}

class _Book extends StatelessWidget {
  const _Book({required this.width, required this.color, required this.indent});

  final double width;
  final Color color;
  final double indent;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Padding(
      padding: EdgeInsets.only(left: indent),
      child: Container(
        width: width,
        height: 13.h,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(4.r),
        ),
        child: Row(
          children: [
            SizedBox(width: 7.w),
            // A thin "pages" edge to hint at a book spine.
            Container(
              width: 2.w,
              height: 13.h,
              color: colors.surfaceContainerLowest.withValues(alpha: 0.6),
            ),
          ],
        ),
      ),
    );
  }
}

/// Paints the soft, non-interactive backdrop behind the floating cards.
class _HeroBackdropPainter extends CustomPainter {
  const _HeroBackdropPainter({
    required this.blobA,
    required this.blobB,
    required this.dot,
    required this.arc,
  });

  final Color blobA;
  final Color blobB;
  final Color dot;
  final Color arc;

  @override
  void paint(Canvas canvas, Size size) {
    final blur = const MaskFilter.blur(BlurStyle.normal, 34);

    canvas.drawCircle(
      Offset(size.width * 0.86, size.height * 0.22),
      size.height * 0.30,
      Paint()
        ..color = blobA
        ..maskFilter = blur,
    );
    canvas.drawCircle(
      Offset(size.width * 0.08, size.height * 0.82),
      size.height * 0.26,
      Paint()
        ..color = blobB
        ..maskFilter = blur,
    );

    // Orbit arc around the centre.
    canvas.drawArc(
      Rect.fromCircle(
        center: Offset(size.width * 0.5, size.height * 0.48),
        radius: size.shortestSide * 0.46,
      ),
      -0.5,
      2.3,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round
        ..color = arc,
    );

    // Faint dotted grid.
    final dotPaint = Paint()..color = dot;
    const gap = 26.0;
    for (double y = gap; y < size.height; y += gap) {
      for (double x = gap; x < size.width; x += gap) {
        canvas.drawCircle(Offset(x, y), 1.1, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(_HeroBackdropPainter oldDelegate) {
    return oldDelegate.blobA != blobA ||
        oldDelegate.blobB != blobB ||
        oldDelegate.dot != dot ||
        oldDelegate.arc != arc;
  }
}
