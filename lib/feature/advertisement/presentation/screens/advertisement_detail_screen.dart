import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';
import '../widgets/advertisement_card.dart';

/// One advertisement's page — `/advertisements/:id`.
///
/// The endpoint hands back nothing a list item didn't already have, so this
/// screen earns its place by being the deliberate step between "I saw a promo
/// in a course app" and "I am now on a third-party website": it names the
/// advertiser's destination, labels the placement as paid, and makes the
/// outbound tap an explicit choice rather than a mis-tap on a carousel.
class AdvertisementDetailScreen extends StatelessWidget {
  const AdvertisementDetailScreen({super.key, required this.id, this.seed});

  final int id;

  /// The list item the user tapped, when there was one. Renders instantly
  /// while the fetch confirms it, and keeps the page usable if that fails.
  final AdvertisementModel? seed;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<AdvertisementDetailCubit>(
      create: (_) => locator<AdvertisementDetailCubit>()..load(id, seed: seed),
      child: _AdvertisementDetailView(id: id),
    );
  }
}

class _AdvertisementDetailView extends StatelessWidget {
  const _AdvertisementDetailView({required this.id});

  final int id;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AdvertisementDetailCubit>();
    return BaseScaffoldWrapper(
      appBar: AppBar(title: const Text('Sponsored')),
      isScreenScrollable: true,
      onPullToRefresh: () => cubit.load(id),
      body: BlocBuilder<AdvertisementDetailCubit, AdvertisementDetailState>(
        builder: (context, state) {
          return AnimatedContentSwitcher(
            child: switch (state.status) {
              AdvertisementDetailStatus.loading => const _DetailSkeleton(
                key: ValueKey('ad-loading'),
              ),
              AdvertisementDetailStatus.failure => AppErrorView(
                key: const ValueKey('ad-error'),
                failure: state.failure!,
                onRetry: () => cubit.load(id),
              ),
              AdvertisementDetailStatus.success => _DetailBody(
                key: const ValueKey('ad-content'),
                ad: state.ad!,
              ),
            },
          );
        },
      ),
    );
  }
}

class _DetailBody extends StatelessWidget {
  const _DetailBody({super.key, required this.ad});

  final AdvertisementModel ad;

  @override
  Widget build(BuildContext context) {
    final description = ad.description;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(
        bottom: AppConstants.spacingXl + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        const SizedBox(height: AppConstants.spacingMd),
        FadeSlideIn(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppConstants.radiusImage),
            child: AspectRatio(
              aspectRatio: AdvertisementCard.defaultAspectRatio,
              child: AdaptiveImage(
                imageUrl: ad.imageUrl,
                fit: BoxFit.cover,
                borderRadius: BorderRadius.zero,
                semanticLabel: ad.title,
                placeholderBuilder: (_) => const _ImageFallback(),
                errorBuilder: (_, _) => const _ImageFallback(),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppConstants.spacingLg),
        FadeSlideIn(
          delay: const Duration(milliseconds: 70),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SponsoredTag(onLight: true),
              const SizedBox(height: AppConstants.spacingSm),
              if (ad.title.isNotEmpty)
                Text(
                  ad.title,
                  style: context.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
              if (description != null) ...[
                const SizedBox(height: AppConstants.spacingSm),
                Text(
                  description,
                  style: context.textTheme.bodyLarge?.copyWith(height: 1.45),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppConstants.spacingLg),
        FadeSlideIn(
          delay: const Duration(milliseconds: 140),
          child: _Destination(ad: ad),
        ),
      ],
    );
  }
}

/// The one action on the page, plus an honest note about where it goes.
///
/// Three cases, and the third is the one worth getting right: an ad with no
/// course and no link has nowhere to send anyone, so it says so instead of
/// offering a button that does nothing.
class _Destination extends StatelessWidget {
  const _Destination({required this.ad});

  final AdvertisementModel ad;

  Future<void> _openLink(BuildContext context, String url) async {
    final opened = await openExternalUrl(url);
    if (!opened && context.mounted) {
      context.showSnackBar("Couldn't open this link", isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final courseId = ad.courseId;
    final link = ad.linkUrl;

    if (courseId != null) {
      return CustomButton(
        text: ad.ctaLabel ?? 'View course',
        icon: const Icon(Icons.school_outlined, size: 20),
        onPressed: () => context.pushNamed(
          AppRoutes.courseDetail,
          pathParameters: {'id': '$courseId'},
        ),
      );
    }

    if (link != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CustomButton(
            text: ad.ctaLabel ?? 'Visit site',
            icon: const Icon(Icons.open_in_new_rounded, size: 20),
            onPressed: () => _openLink(context, link),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          // Naming the host is the cheapest anti-phishing measure there is:
          // the user sees where the button goes before they press it.
          Text(
            'Opens ${_host(link)} in your browser',
            textAlign: TextAlign.center,
            style: context.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      );
    }

    return Text(
      'This promotion has no link.',
      style: context.textTheme.bodyMedium?.copyWith(
        color: colors.onSurfaceVariant,
      ),
    );
  }

  /// The bare host, or the raw string when it isn't parseable — never an
  /// exception, and never a blank line where the destination should be.
  static String _host(String url) {
    final normalised = url.contains('://') ? url : 'https://$url';
    final host = Uri.tryParse(normalised)?.host ?? '';
    return host.isEmpty ? url : host;
  }
}

class _ImageFallback extends StatelessWidget {
  const _ImageFallback();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.colors.surfaceContainerHigh,
    child: Icon(
      Icons.campaign_outlined,
      size: 48,
      color: context.colors.onSurfaceVariant,
    ),
  );
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton({super.key});

  @override
  Widget build(BuildContext context) => ListView(
    physics: const NeverScrollableScrollPhysics(),
    children: const [
      SizedBox(height: AppConstants.spacingMd),
      AspectRatio(
        aspectRatio: AdvertisementCard.defaultAspectRatio,
        child: ShimmerBox(),
      ),
      SizedBox(height: AppConstants.spacingLg),
      ShimmerBox(width: 90, height: 18),
      SizedBox(height: AppConstants.spacingSm),
      ShimmerBox(height: 26),
      SizedBox(height: AppConstants.spacingSm),
      ShimmerBox(width: 220, height: 26),
      SizedBox(height: AppConstants.spacingLg),
      ShimmerBox(height: 52),
    ],
  );
}
