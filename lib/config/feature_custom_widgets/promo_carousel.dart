import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/index.dart';

/// The shell every full-width promotional strip shares: a paged, optionally
/// auto-advancing viewport with dot indicators underneath.
///
/// Extracted so `BannerCarousel` (`GET /banners`) and `AdvertisementStrip`
/// (`GET /advertisements`) can't drift apart — they sit on the same screen and
/// two hand-rolled carousels with different timings and dot styling would read
/// as a bug. Callers own what a page *looks* like; this owns paging.
class PromoCarousel extends StatefulWidget {
  const PromoCarousel({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    required this.height,
    this.autoAdvance = const Duration(seconds: 4),
    this.viewportFraction = 0.98,
  });

  final int itemCount;
  final Widget Function(BuildContext context, int index) itemBuilder;

  /// Fixed rather than intrinsic: a PageView needs a bounded height, and pages
  /// of differing heights would make the strip jump as it advances.
  final double height;

  /// Null, or a single page, disables auto-advance.
  final Duration? autoAdvance;

  final double viewportFraction;

  @override
  State<PromoCarousel> createState() => _PromoCarouselState();
}

class _PromoCarouselState extends State<PromoCarousel> {
  late final PageController _controller = PageController(
    viewportFraction: widget.viewportFraction,
  );
  int _page = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(PromoCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The list can arrive after the first build (one ad, then three), and a
    // strip that never starts advancing because it was built empty is a
    // silent failure.
    if (oldWidget.itemCount != widget.itemCount ||
        oldWidget.autoAdvance != widget.autoAdvance) {
      _syncTimer();
      if (_page >= widget.itemCount) _page = 0;
    }
  }

  void _syncTimer() {
    _timer?.cancel();
    final interval = widget.autoAdvance;
    if (interval == null || widget.itemCount < 2) return;
    _timer = Timer.periodic(interval, (_) => _advance());
  }

  void _advance() {
    if (!_controller.hasClients || widget.itemCount < 2) return;
    _controller.animateToPage(
      (_page + 1) % widget.itemCount,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOut,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.itemCount == 0) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: widget.height,
          child: PageView.builder(
            controller: _controller,
            itemCount: widget.itemCount,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: widget.itemBuilder,
          ),
        ),
        if (widget.itemCount > 1) ...[
          const SizedBox(height: AppConstants.spacingSm),
          _Dots(count: widget.itemCount, active: _page),
        ],
      ],
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.active});

  final int count;
  final int active;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == active ? 18 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: i == active ? colors.primary : colors.outlineVariant,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
  }
}
