import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../../home/models/index.dart';
import '../../../home/presentation/widgets/module_slot_card.dart';

/// Diameter of a resting day chip, and of the selected one. Fixed sizes — the
/// label scales down to fit rather than stretching the circle — so where any
/// chip sits is arithmetic, known before the first frame is laid out.
const double _restSize = 40;
const double _focusSize = 64;

/// The dashed run of timeline between two neighbouring chips. Each chip owns
/// half of it on either side as tap area.
const double _linkLength = 20;

/// One glide: the new chip growing into the centre, the old one shrinking
/// back, and the scroll carrying the row between them — one duration and one
/// curve, so the chip arrives in the middle just as it finishes growing.
const Duration _glide = Duration(milliseconds: 340);
const Curve _glideCurve = Curves.easeOutCubic;

/// How strongly a resting chip carries its status colour: the fill, then the
/// edge that outlines it. One dial — raise them together and every state
/// (done, live, locked, slot card) deepens by the same amount.
const double _chipWash = 0.20;
const double _chipEdge = 0.42;

/// How far in from each side the row fades out, at most. Wide enough that the
/// chips two places out read as "more this way", as in a wheel picker.
const double _fadeWidth = 96;

/// Corner radius of a slot tile at rest and selected. Day chips are circles;
/// the squarer tile is what says "this isn't a day".
const double _tileRadius = AppConstants.radius * 2;
const double _tileFocusRadius = AppConstants.radius * 3;

/// Inside padding beside a slot tile's label, at rest and selected.
const double _tilePad = AppConstants.spacingSm;
const double _tileFocusPad = AppConstants.spacingSm + AppConstants.spacingXs;

/// The day picker above the class: "D1 / D2 / …" for the cohort's classes and
/// a tile for each slot card (offer, payment, notice, ad), strung on one
/// dashed timeline in feed order.
///
/// The selected chip is drawn large, brand-filled and **centred**. The strip
/// opens centred on whatever [selectedModuleId] is — the player picks today's
/// class — and every later change of selection, from a tap or from elsewhere,
/// glides the new chip into the middle while it grows and the old one shrinks
/// back. The row still scrolls freely for browsing; its edges fade so it reads
/// as carrying on past the screen.
///
/// Selection lives with the caller: a tap only reports through [onSelected],
/// and the strip follows whatever [selectedModuleId] says next.
class LearnDayStrip extends StatefulWidget {
  const LearnDayStrip({
    super.key,
    required this.modules,
    required this.selectedModuleId,
    required this.onSelected,
  });

  /// The whole feed in order — classes and slot cards, one chip each.
  final List<CourseModuleModel> modules;
  final int? selectedModuleId;

  /// Called on every tap, the chip already open included: picking a day again
  /// is how a student asks for its latest state.
  final ValueChanged<int> onSelected;

  @override
  State<LearnDayStrip> createState() => _LearnDayStripState();
}

typedef _ChipWidths = ({double rest, double focus});

class _LearnDayStripState extends State<LearnDayStrip> {
  ScrollController? _scroll;
  List<String> _labels = const [];

  /// Every chip's width at rest and selected — the strip's whole layout, as
  /// numbers. Slot tiles measure their label; day chips are fixed circles.
  List<_ChipWidths> _widths = const [];

  /// The chips that are today's — see [_findToday].
  Set<int> _today = const {};

  bool _reduceMotion = false;

  int get _selected {
    final i = widget.modules.indexWhere((m) => m.id == widget.selectedModuleId);
    return i < 0 ? 0 : i;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    final before = _widths;
    _measure();
    final scroll = _scroll;
    if (scroll == null) {
      // Made here rather than in initState: the opening offset depends on the
      // slot labels' widths, which need the theme and the text scale. Not kept
      // in page storage — reopening the player re-centres on its own pick.
      _scroll = ScrollController(
        initialScrollOffset: _offsetFor(_selected),
        keepScrollOffset: false,
      );
    } else if (!_sameWidths(before, _widths)) {
      // The text scale moved, and every offset with it.
      _centreSelected(animate: false);
    }
  }

  @override
  void didUpdateWidget(covariant LearnDayStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = _widths;
    if (!identical(oldWidget.modules, widget.modules)) _measure();
    if (oldWidget.selectedModuleId != widget.selectedModuleId) {
      _centreSelected(animate: true);
    } else if (!_sameWidths(before, _widths)) {
      _centreSelected(animate: false);
    }
  }

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  /// Which chips are today's: by date wherever the feed dates a class today,
  /// and otherwise the status fallback ([CourseModuleModel.isToday]) for the
  /// first class it matches only. An undated feed can read `scheduled` on
  /// every class still ahead, and a strip with five "today" rings has none.
  void _findToday() {
    final classes = [
      for (final (i, m) in widget.modules.indexed)
        if (!m.isSlot) (i, m),
    ];
    final dated = {
      for (final (i, m) in classes)
        if (m.isDatedToday) i,
    };
    // A notice published for today is today's too — it sits on its day in
    // the strip (see LearnCubit.arrangeFeed) and reads as current.
    final noticesToday = {
      for (final (i, m) in widget.modules.indexed)
        if (m.type == ModuleType.notification && m.isDatedToday) i,
    };
    if (dated.isNotEmpty || noticesToday.isNotEmpty) {
      _today = {...dated, ...noticesToday};
      if (dated.isNotEmpty) return;
    }
    for (final (i, m) in classes) {
      if (m.isToday) {
        _today = {...noticesToday, i};
        return;
      }
    }
    _today = noticesToday;
  }

  void _measure() {
    _findToday();
    _labels = moduleTabLabels(widget.modules);
    final text = context.textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    double labelWidth(String label, TextStyle? style) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    _widths = [
      for (final (i, module) in widget.modules.indexed)
        module.isSlot
            ? (
                rest: math.max(
                  _restSize,
                  (labelWidth(_labels[i], _tileLabelStyle(text, false)) +
                          2 * _tilePad)
                      .ceilToDouble(),
                ),
                focus: math.max(
                  _focusSize,
                  (labelWidth(_labels[i], _tileLabelStyle(text, true)) +
                          2 * _tileFocusPad)
                      .ceilToDouble(),
                ),
              )
            : (rest: _restSize, focus: _focusSize),
    ];
  }

  static bool _sameWidths(List<_ChipWidths> a, List<_ChipWidths> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// The scroll offset that puts chip [s] dead centre while it's selected.
  ///
  /// The row is padded so the first chip, selected, is centred at offset 0
  /// (see [build]). From there every chip before [s] — all of them resting —
  /// adds its width and a link, and [s] itself the difference between its
  /// selected half-width and the first chip's.
  double _offsetFor(int s) {
    if (_widths.isEmpty) return 0;
    var offset = (_widths[s].focus - _widths.first.focus) / 2;
    for (var j = 0; j < s; j++) {
      offset += _widths[j].rest + _linkLength;
    }
    return offset;
  }

  /// Brings the selected chip to the middle once this frame is laid out.
  ///
  /// That's the frame the chips began resizing in, so the scroll trails the
  /// resize by a single frame on the same duration and curve: the chip's
  /// distance from centre closes as its size grows, and the offset it ends on
  /// is worked out from the finished sizes, so it settles exactly mid-strip.
  void _centreSelected({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final scroll = _scroll;
      if (!mounted || scroll == null || !scroll.hasClients) return;
      final position = scroll.position;
      final target = _offsetFor(_selected);
      if ((position.pixels - target).abs() < 0.5) return;
      if (animate &&
          !_reduceMotion &&
          position is ScrollPositionWithSingleContext) {
        position.beginActivity(
          _GlideActivity(
            position,
            from: position.pixels,
            to: target,
            vsync: position.context.vsync,
          ),
        );
      } else {
        position.jumpTo(target);
      }
    });
  }

  void _onTap(int index) {
    HapticFeedback.selectionClick();
    widget.onSelected(widget.modules[index].id);
    // Re-picking the open chip doesn't change the selection, so nothing else
    // would bring it back to the middle after a browse.
    if (index == _selected) _centreSelected(animate: true);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.modules.isEmpty) return const SizedBox.shrink();
    final colors = context.colors;
    final selected = _selected;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: colors.outlineVariant, width: 0.5),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final fade = width > 0
              ? math.min(_fadeWidth, width * 0.24) / width
              : 0.0;
          // Padded so the first and last chips can reach the middle too: a
          // selected D1 sits centred, not pinned to the left edge.
          final lead = math.max(
            0.0,
            (width - _widths.first.focus - _linkLength) / 2,
          );
          final trail = math.max(
            0.0,
            (width - _widths.last.focus - _linkLength) / 2,
          );
          return ShaderMask(
            blendMode: BlendMode.dstIn,
            // A mask: only the alpha matters. Two steps per edge so the fade
            // eases in instead of cutting a straight ramp.
            shaderCallback: (bounds) => LinearGradient(
              colors: [
                Colors.black.withValues(alpha: 0),
                Colors.black.withValues(alpha: 0.3),
                Colors.black,
                Colors.black,
                Colors.black.withValues(alpha: 0.3),
                Colors.black.withValues(alpha: 0),
              ],
              stops: [0, fade / 2, fade, 1 - fade, 1 - fade / 2, 1],
            ).createShader(bounds),
            child: SingleChildScrollView(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.fromLTRB(
                lead,
                AppConstants.spacingSm,
                trail,
                // Room for the selected chip's glow.
                AppConstants.spacingSm + AppConstants.spacingXs,
              ),
              child: CustomPaint(
                painter: _TimelinePainter(
                  color: colors.outlineVariant,
                  start: (_linkLength + _widths.first.rest) / 2,
                  endInset: (_linkLength + _widths.last.rest) / 2,
                ),
                child: Row(
                  // The timeline runs left to right whatever the locale, and
                  // the offsets above are worked out that way.
                  textDirection: TextDirection.ltr,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final (i, module) in widget.modules.indexed)
                      _StripChip(
                        module: module,
                        label: _labels[i],
                        selected: i == selected,
                        today: _today.contains(i),
                        width: i == selected
                            ? _widths[i].focus
                            : _widths[i].rest,
                        reduceMotion: _reduceMotion,
                        onTap: () => _onTap(i),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A slot tile's label style — shared by the tile and by the measuring that
/// sizes it, so the two can't drift apart.
TextStyle? _tileLabelStyle(TextTheme text, bool focused) => focused
    ? text.labelMedium?.copyWith(fontWeight: FontWeight.w800, height: 1.1)
    : text.labelSmall?.copyWith(fontWeight: FontWeight.w700, height: 1.1);

/// What a chip's badge says, when it says anything.
typedef _BadgeSpec = ({IconData icon, Color color, bool pulse});

/// One day circle or slot tile, with half a link of tap area either side and
/// the full height of the row — so a resting 40pt chip is still a 60×64
/// target.
///
/// The strip carries two things at once — which class is *open*, and what
/// state each class is *in* — so they're drawn with different weights.
/// Selection is size plus the only solid fill on the row; status is a soft
/// wash of its own colour and a small badge on the rim.
class _StripChip extends StatefulWidget {
  const _StripChip({
    required this.module,
    required this.label,
    required this.selected,
    required this.today,
    required this.width,
    required this.reduceMotion,
    required this.onTap,
  });

  final CourseModuleModel module;
  final String label;
  final bool selected;

  /// Whether this is today's class, as the strip worked it out — not
  /// [CourseModuleModel.isToday], which an undated feed can say of several.
  final bool today;

  /// The width to draw at — the chip's rest or selected width.
  final double width;
  final bool reduceMotion;
  final VoidCallback onTap;

  @override
  State<_StripChip> createState() => _StripChipState();
}

class _StripChipState extends State<_StripChip> {
  bool _pressed = false;

  void _press(bool pressed) {
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

  /// The hue that stands for this chip's state, and the badge that names it.
  /// A class further out than today has neither — nothing has happened to it
  /// yet, and nothing is about to.
  (Color, _BadgeSpec?) _status(BuildContext context) {
    final colors = context.colors;
    final module = widget.module;
    final _BadgeSpec lock = (
      icon: Icons.lock_rounded,
      color: colors.onSurfaceVariant,
      pulse: false,
    );
    // Slot tiles carry their own glyph inside; only a padlock is worth adding.
    if (module.isSlot) {
      return (module.type.tint(context), module.isLocked ? lock : null);
    }
    if (module.isLive) {
      return (
        colors.error,
        (icon: Icons.sensors_rounded, color: colors.error, pulse: true),
      );
    }
    // The class the student is on (the server's `isCurrent`) takes the brand
    // hue even when it isn't today, so the strip says which day they're up
    // to. A locked one keeps its padlock — the colour says "here", the badge
    // "shut".
    if (module.isLocked) {
      return (
        module.isCurrent ? colors.primary : colors.onSurfaceVariant,
        lock,
      );
    }
    if (module.isCompleted) {
      final done = AppColors.successColor(context);
      return (done, (icon: Icons.check_rounded, color: done, pulse: false));
    }
    if (widget.today || module.isCurrent) {
      // Only today's *open* class breathes — the one worth hurrying to.
      final open = widget.today && !module.hasEnded;
      return (
        colors.primary,
        open
            ? (icon: Icons.today_rounded, color: colors.primary, pulse: true)
            : null,
      );
    }
    return (colors.onSurfaceVariant, null);
  }

  String get _semanticLabel {
    final module = widget.module;
    final name = module.isSlot
        ? widget.label
        : 'Day ${widget.label.substring(1)}';
    return [
      name,
      if (module.isLive) 'live now' else if (widget.today) 'today',
      if (module.isLocked) 'locked',
      if (module.isCompleted) 'completed',
    ].join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final module = widget.module;
    final selected = widget.selected;
    final duration = widget.reduceMotion ? Duration.zero : _glide;
    final size = selected ? _focusSize : _restSize;
    final (tint, badge) = _status(context);
    // Today's class and the current one wear a brand ring, so they stay
    // findable once the selection has moved elsewhere.
    final ringed = (widget.today || module.isCurrent) && !module.isSlot;
    // Opaque, not a translucent wash: the timeline runs behind the chips and
    // must not show through them.
    final fill = selected
        ? colors.primary
        : Color.alphaBlend(tint.withValues(alpha: _chipWash), colors.surface);
    final edge = selected
        ? colors.primary
        : ringed
        ? colors.primary.withValues(alpha: 0.55)
        : tint.withValues(alpha: _chipEdge);

    final chip = AnimatedContainer(
      duration: duration,
      curve: _glideCurve,
      width: widget.width,
      height: size,
      // Half a link each side, and the rest of the row's height: tap area,
      // drawn transparent, so the timeline shows through it.
      margin: EdgeInsets.symmetric(
        horizontal: _linkLength / 2,
        vertical: (_focusSize - size) / 2,
      ),
      decoration: BoxDecoration(
        color: fill,
        shape: module.isSlot ? BoxShape.rectangle : BoxShape.circle,
        borderRadius: module.isSlot
            ? BorderRadius.circular(selected ? _tileFocusRadius : _tileRadius)
            : null,
        border: Border.all(color: edge, width: ringed && !selected ? 1.5 : 1),
        boxShadow: [
          BoxShadow(
            color: colors.primary.withValues(alpha: selected ? 0.22 : 0),
            blurRadius: 20,
            spreadRadius: -6,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        fit: StackFit.expand,
        children: [
          Center(
            child: module.isSlot
                ? _TileFace(
                    module: module,
                    label: widget.label,
                    selected: selected,
                    tint: tint,
                    duration: duration,
                  )
                : _DayFace(
                    label: widget.label,
                    selected: selected,
                    duration: duration,
                  ),
          ),
          if (badge != null)
            // On the rim at the 45° mark, wherever the chip's size has got to.
            AnimatedPositioned(
              duration: duration,
              curve: _glideCurve,
              right: module.isSlot ? -3 : size * 0.1464 - _StatusBadge.size / 2,
              bottom: module.isSlot
                  ? -3
                  : size * 0.1464 - _StatusBadge.size / 2,
              // Turned inside out on the selected chip: a brand or red badge
              // would all but vanish into the brand fill, and one white disc
              // reads the same whatever the status.
              child: _StatusBadge(badge: badge, inverted: selected),
            ),
        ],
      ),
    );

    return Semantics(
      button: true,
      selected: selected,
      label: _semanticLabel,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: Tooltip(
        message: module.title,
        excludeFromSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapDown: (_) => _press(true),
          onTapUp: (_) => _press(false),
          onTapCancel: () => _press(false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _pressed ? 0.92 : 1,
            duration: widget.reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            child: chip,
          ),
        ),
      ),
    );
  }
}

/// "D10" — small and dark at rest, large and white once selected. The label
/// grows with the circle rather than snapping, and scales down before it
/// would ever touch the rim ("D100", or a big accessibility text size).
class _DayFace extends StatelessWidget {
  const _DayFace({
    required this.label,
    required this.selected,
    required this.duration,
  });

  final String label;
  final bool selected;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = context.textTheme;
    final style = selected
        ? text.headlineMedium?.copyWith(color: colors.onPrimary, height: 1)
        : text.labelLarge?.copyWith(
            color: colors.onSurface,
            fontWeight: FontWeight.w700,
            height: 1,
          );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppConstants.spacingXs),
      child: AnimatedDefaultTextStyle(
        duration: duration,
        curve: _glideCurve,
        style: style ?? const TextStyle(),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(label, maxLines: 1, softWrap: false),
        ),
      ),
    );
  }
}

/// A slot card's glyph over its name ("Offer", "Payment"), in the type's own
/// tint at rest and white once selected — so an announcement never reads as
/// an offer from across the strip.
class _TileFace extends StatelessWidget {
  const _TileFace({
    required this.module,
    required this.label,
    required this.selected,
    required this.tint,
    required this.duration,
  });

  final CourseModuleModel module;
  final String label;
  final bool selected;
  final Color tint;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ink = selected ? colors.onPrimary : tint;
    final style = _tileLabelStyle(
      context.textTheme,
      selected,
    )?.copyWith(color: selected ? colors.onPrimary : colors.onSurface);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppConstants.spacingXs),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Glyph colour and size travel with the fill — a glyph that
            // flipped to white instantly over a still-pinking tile is the
            // flicker this avoids.
            TweenAnimationBuilder<double>(
              duration: duration,
              curve: _glideCurve,
              tween: Tween(end: selected ? 22 : 14),
              builder: (context, size, _) => TweenAnimationBuilder<Color?>(
                duration: duration,
                curve: _glideCurve,
                tween: ColorTween(end: ink),
                builder: (context, color, _) =>
                    Icon(module.type.icon, size: size, color: color ?? ink),
              ),
            ),
            const SizedBox(height: 2),
            AnimatedDefaultTextStyle(
              duration: duration,
              curve: _glideCurve,
              style: style ?? const TextStyle(),
              child: Text(label, maxLines: 1, softWrap: false),
            ),
          ],
        ),
      ),
    );
  }
}

/// The small status mark on a chip's rim: a tick, a padlock, a live signal or
/// today's calendar, ringed in the surface colour so it reads as cut into the
/// chip rather than stuck on top. A live or open-today badge breathes; the
/// rest hold still.
class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.badge, this.inverted = false});

  final _BadgeSpec badge;

  /// Surface-filled with a coloured glyph — for the selected chip.
  final bool inverted;

  static const double size = 16;

  @override
  Widget build(BuildContext context) {
    final surface = context.colors.surface;
    final mark = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: inverted ? surface : badge.color,
        shape: BoxShape.circle,
        border: Border.all(color: surface, width: 1.5),
      ),
      child: Icon(badge.icon, size: 9, color: inverted ? badge.color : surface),
    );
    return badge.pulse ? SoftPulse(minOpacity: 0.35, child: mark) : mark;
  }
}

/// [ScrollPosition.animateTo]'s activity without its pointer block. A
/// programmatic scroll normally swallows every tap until it settles, and a
/// student who taps D11 a beat after D10 should get D11, not nothing. A touch
/// on the strip still stops the glide where it is, as any scroll does.
class _GlideActivity extends DrivenScrollActivity {
  _GlideActivity(
    super.delegate, {
    required super.from,
    required super.to,
    required super.vsync,
  }) : super(duration: _glide, curve: _glideCurve);

  @override
  bool get shouldIgnorePointer => false;
}

/// The dashed timeline the chips are strung on — one line from the first
/// chip's centre to the last's, drawn behind them, so only the runs between
/// chips show and it never has to know where a chip is mid-glide.
class _TimelinePainter extends CustomPainter {
  const _TimelinePainter({
    required this.color,
    required this.start,
    required this.endInset,
  });

  final Color color;

  /// Where the line begins, from the left edge, and stops short of the right.
  final double start;
  final double endInset;

  static const double _dash = 3;
  static const double _gap = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final y = size.height / 2;
    final end = size.width - endInset;
    for (var x = start; x < end; x += _dash + _gap) {
      canvas.drawLine(Offset(x, y), Offset(math.min(x + _dash, end), y), paint);
    }
  }

  @override
  bool shouldRepaint(_TimelinePainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.start != start ||
      oldDelegate.endInset != endInset;
}
