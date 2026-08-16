import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';

/// A live "Starts in 2h 14m" / "Ends in 12m 30s" pill for a class happening
/// **today** — it stays hidden for classes on another day, where a ticking
/// number says nothing a date doesn't.
///
/// The one-second [Timer] lives here, in a leaf that renders a single row, and
/// a tick only calls `setState` when the rendered label actually changed. A
/// ticker any higher up would rebuild the player, the day tabs and every tab
/// body once a second.
class ClassCountdown extends StatefulWidget {
  const ClassCountdown({super.key, this.startsAt, this.endsAt});

  final DateTime? startsAt;
  final DateTime? endsAt;

  @override
  State<ClassCountdown> createState() => _ClassCountdownState();
}

class _ClassCountdownState extends State<ClassCountdown> {
  Timer? _timer;

  /// What to draw right now — null while there's nothing to count towards.
  ({String label, bool live})? _view;

  @override
  void initState() {
    super.initState();
    _view = _compute();
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant ClassCountdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.startsAt != widget.startsAt ||
        oldWidget.endsAt != widget.endsAt) {
      _view = _compute();
      _syncTimer();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Runs the clock only while some deadline is still ahead. It keeps ticking
  /// for a class that isn't today so the pill can appear on its own when the
  /// date rolls over on a screen left open.
  void _syncTimer() {
    final wanted = _deadline() != null;
    if (wanted == (_timer != null)) return;
    _timer?.cancel();
    _timer = wanted
        ? Timer.periodic(const Duration(seconds: 1), (_) => _tick())
        : null;
  }

  void _tick() {
    final next = _compute();
    if (next?.label == _view?.label && next?.live == _view?.live) {
      // Same text as last second — nothing to repaint.
      _syncTimer();
      return;
    }
    setState(() => _view = next);
    _syncTimer();
  }

  /// The next moment worth counting towards: the start until the class opens,
  /// then the end while it runs.
  ({DateTime at, bool live})? _deadline() {
    final now = DateTime.now();
    final start = widget.startsAt?.toLocal();
    final end = widget.endsAt?.toLocal();
    if (start != null && start.isAfter(now)) return (at: start, live: false);
    if (end != null && end.isAfter(now)) return (at: end, live: true);
    return null;
  }

  ({String label, bool live})? _compute() {
    final deadline = _deadline();
    if (deadline == null) return null;
    final now = DateTime.now();
    if (!deadline.at.isSameDayAs(now)) return null;
    final left = deadline.at.difference(now);
    return (
      label: '${deadline.live ? 'Ends in' : 'Starts in'} ${_remaining(left)}',
      live: deadline.live,
    );
  }

  /// Coarse while the wait is long, precise when it's nearly up — which also
  /// means the label (and so this widget) changes once a minute, not once a
  /// second, for anything more than an hour out.
  String _remaining(Duration left) {
    final hours = left.inHours;
    final minutes = left.inMinutes % 60;
    final seconds = left.inSeconds % 60;
    if (hours > 0) return '${hours}h ${minutes}m';
    if (minutes > 0) {
      return '${minutes}m ${seconds.toString().padLeft(2, '0')}s';
    }
    return '${seconds}s';
  }

  @override
  Widget build(BuildContext context) {
    final view = _view;
    if (view == null) return const SizedBox.shrink();
    final colors = context.colors;
    final tint = view.live ? colors.error : colors.primary;
    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.spacingSm),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppConstants.spacingSm + 2,
            vertical: AppConstants.spacingXs - 1,
          ),
          decoration: BoxDecoration(
            color: tint.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(AppConstants.radius * 2),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                view.live ? Icons.sensors_rounded : Icons.timer_outlined,
                size: 13,
                color: tint,
              ),
              const SizedBox(width: AppConstants.spacingXs + 1),
              Text(
                view.label,
                style: context.textTheme.labelSmall?.copyWith(
                  color: tint,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
