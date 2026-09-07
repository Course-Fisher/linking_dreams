import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';

/// Auto-advancing full-width carousel for `HomeData.banners`, with dot
/// indicators tracking the current page.
class BannerCarousel extends StatefulWidget {
  const BannerCarousel({super.key, required this.banners});

  final List<BannerModel> banners;

  @override
  State<BannerCarousel> createState() => _BannerCarouselState();
}

class _BannerCarouselState extends State<BannerCarousel> {
  late final PageController _controller = PageController(
    viewportFraction: 0.98,
  );
  int _page = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.banners.length > 1) {
      _timer = Timer.periodic(const Duration(seconds: 4), (_) => _advance());
    }
  }

  void _advance() {
    if (!_controller.hasClients) return;
    final next = (_page + 1) % widget.banners.length;
    _controller.animateToPage(
      next,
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

  /// Opens a banner's [url] in the external browser, with a fallback message
  /// if the platform can't handle it.
  Future<void> _openBanner(BuildContext context, String url) async {
    final opened = await openExternalUrl(url);
    if (!opened && context.mounted) {
      context.showSnackBar('Could not open this link');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 180,
          child: PageView.builder(
            controller: _controller,
            itemCount: widget.banners.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (context, index) {
              final banner = widget.banners[index];
              final title = banner.title;
              final hasTitle = title != null && title.isNotEmpty;
              final link = banner.link;
              final hasLink = link != null && link.trim().isNotEmpty;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: GestureDetector(
                  onTap: hasLink ? () => _openBanner(context, link) : null,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(
                      AppConstants.radiusImage,
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        AdaptiveImage(
                          imageUrl: banner.imageUrl,
                          width: double.infinity,
                          borderRadius: BorderRadius.zero,
                          loadingBuilder: (_) => const _BannerLoading(),
                          placeholderBuilder: (_) =>
                              _BannerFallback(title: banner.title),
                          errorBuilder: (_, _) =>
                              _BannerFallback(title: banner.title),
                        ),
                        if (hasTitle) ...[
                          // Bottom-up scrim so the headline stays legible on any
                          // image without a boxy background behind it.
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                stops: [0.4, 1.0],
                                colors: [Colors.transparent, Color(0xCC000000)],
                              ),
                            ),
                          ),
                          Positioned(
                            left: AppConstants.spacingMd,
                            right: AppConstants.spacingMd,
                            bottom: AppConstants.spacingMd,
                            child: Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: context.textTheme.titleMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                height: 1.15,
                                shadows: const [
                                  Shadow(color: Colors.black54, blurRadius: 8),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        if (widget.banners.length > 1) ...[
          const SizedBox(height: AppConstants.spacingSm),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < widget.banners.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _page ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: i == _page
                        ? context.colors.primary
                        : context.colors.outlineVariant,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _BannerFallback extends StatelessWidget {
  const _BannerFallback({this.title});

  final String? title;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [colors.primary, colors.primaryContainer],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      child: Text(
        title ?? AppConstants.appName,
        textAlign: TextAlign.center,
        style: context.textTheme.titleMedium?.copyWith(
          color: colors.onPrimary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _BannerLoading extends StatelessWidget {
  const _BannerLoading();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.colors.surfaceContainerHigh,
      child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
    );
  }
}
