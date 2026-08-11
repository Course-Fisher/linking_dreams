import 'package:flutter/material.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../../home/models/index.dart';
import '../../../webview/presentation/screens/video_player_screen.dart';

/// A promo `type: "offer"` module — e.g. "your first 2 live classes are free".
///
/// Reads as an advertisement rather than course content: artwork leads, then
/// the pitch, then a call-to-action whose label comes from `offerData.layout`
/// ("info" → "Info"). [onRespond] posts the student's response and returns the
/// failure (or null on success); once responded the button settles into a done
/// state.
///
/// [compact] trades the 16:9 hero for a small leading thumbnail — used where
/// vertical space is scarce, like above the course player.
class OfferCard extends StatefulWidget {
  const OfferCard({
    super.key,
    required this.module,
    required this.onRespond,
    this.compact = false,
  });

  final CourseModuleModel module;
  final Future<Failure?> Function() onRespond;
  final bool compact;

  @override
  State<OfferCard> createState() => _OfferCardState();
}

class _OfferCardState extends State<OfferCard> {
  bool _sending = false;

  Future<void> _respond() async {
    setState(() => _sending = true);
    final failure = await widget.onRespond();
    if (!mounted) return;
    setState(() => _sending = false);
    context.showSnackBar(
      failure?.message ?? "You're in — we'll be in touch about this offer.",
      isError: failure != null,
    );
  }

  bool get _responded => widget.module.hasResponded ?? false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final offerData = widget.module.offerData;
    final image = offerData?.image;
    final videoUrl = offerData?.videoUrl;


    return Container(
      margin: EdgeInsets.only(
        bottom: widget.compact ? 0 : AppConstants.spacingMd,
      ),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.06),
        borderRadius: widget.compact
            ? BorderRadius.zero
            : BorderRadius.circular(AppConstants.radius + 4),
        border: widget.compact
            ? Border(
                bottom: BorderSide(
                  color: colors.primary.withValues(alpha: 0.25),
                ),
              )
            : Border.all(color: colors.primary.withValues(alpha: 0.25)),
      ),
      clipBehavior: Clip.antiAlias,
      child: widget.compact
          ? _CompactLayout(
              state: this,
              image: (image != null && image.isNotEmpty) ? image : null,
            )
          : _FullLayout(
              state: this,
              image: (image != null && image.isNotEmpty) ? image : null,
              videoUrl:
                  (videoUrl != null && videoUrl.isNotEmpty) ? videoUrl : null,
            ),
    );
  }
}

/// Artwork / video on top, then copy, then a full-width CTA.
class _FullLayout extends StatelessWidget {
  const _FullLayout({
    required this.state,
    required this.image,
    this.videoUrl,
  });

  final _OfferCardState state;
  final String? image;

  /// YouTube or Drive link — takes priority over [image] when present.
  final String? videoUrl;

  @override
  Widget build(BuildContext context) {
    final module = state.widget.module;
    final description = module.description?.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (videoUrl != null || image != null)
          _OfferMedia(
            videoUrl: videoUrl,
            imageUrl: image,
            title: module.title,
          ),
        Padding(
          padding: const EdgeInsets.all(AppConstants.spacingMd),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const _OfferTag(),
              const SizedBox(height: AppConstants.spacingXs),
              Text(
                module.title,
                style: context.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  height: 1.3,
                ),
              ),
              if (description != null && description.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  stripHtml(description),
                  style: context.textTheme.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
              const SizedBox(height: AppConstants.spacingMd),
              if (state._responded)
                const _RespondedRow()
              else
                CustomButton(
                  text: module.offerData?.actionLabel ?? 'Info',
                  isLoading: state._sending,
                  onPressed: state._sending ? null : state._respond,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A single row — thumbnail, title, inline CTA — for space-constrained screens.
class _CompactLayout extends StatelessWidget {
  const _CompactLayout({required this.state, required this.image});

  final _OfferCardState state;
  final String? image;

  @override
  Widget build(BuildContext context) {
    final module = state.widget.module;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingMd,
        vertical: AppConstants.spacingSm,
      ),
      child: Row(
        children: [
          if (image != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(AppConstants.radius),
              child: AdaptiveImage(
                imageUrl: image!,
                width: 44,
                height: 44,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: AppConstants.spacingSm + 2),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const _OfferTag(),
                const SizedBox(height: 2),
                Text(
                  module.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppConstants.spacingSm),
          if (state._responded)
            Icon(
              Icons.check_circle_rounded,
              size: 20,
              color: AppColors.successColor(context),
            )
          else
            // A compact pill rather than CustomButton: its 52px height would
            // dominate the strip, and a non-full-width button inherits this
            // Row's unbounded width.
            _CompactCta(
              label: module.offerData?.actionLabel ?? 'Info',
              busy: state._sending,
              onTap: state._respond,
            ),
        ],
      ),
    );
  }
}

/// The compact strip's call-to-action: a small filled pill that sizes to its
/// label, so it can sit inside a Row without inheriting unbounded width.
class _CompactCta extends StatelessWidget {
  const _CompactCta({
    required this.label,
    required this.busy,
    required this.onTap,
  });

  final String label;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.primary,
      borderRadius: BorderRadius.circular(AppConstants.radius),
      child: InkWell(
        onTap: busy ? null : onTap,
        borderRadius: BorderRadius.circular(AppConstants.radius),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppConstants.spacingMd,
            vertical: AppConstants.spacingSm,
          ),
          child: busy
              ? SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.onPrimary,
                  ),
                )
              : Text(
                  label,
                  style: context.textTheme.labelMedium?.copyWith(
                    color: colors.onPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
        ),
      ),
    );
  }
}

class _OfferTag extends StatelessWidget {
  const _OfferTag();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.local_offer_rounded, size: 13, color: colors.primary),
        const SizedBox(width: 5),
        Text(
          'OFFER',
          style: context.textTheme.labelSmall?.copyWith(
            color: colors.primary,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),
      ],
    );
  }
}

class _RespondedRow extends StatelessWidget {
  const _RespondedRow();

  @override
  Widget build(BuildContext context) {
    final success = AppColors.successColor(context);
    return Row(
      children: [
        Icon(Icons.check_circle_rounded, size: 18, color: success),
        const SizedBox(width: AppConstants.spacingSm),
        Text(
          'Requested',
          style: context.textTheme.labelLarge?.copyWith(
            color: success,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

/// Renders the hero media for an offer card.
///
/// Priority order:
///   1. [videoUrl] (YouTube or Drive) → tappable [VideoThumbnail]
///   2. [imageUrl] (any static URL)   → plain [AdaptiveImage]
///
/// Both keep the 16:9 aspect ratio so the card height is consistent.
class _OfferMedia extends StatelessWidget {
  const _OfferMedia({
    required this.title,
    this.videoUrl,
    this.imageUrl,
  }) : assert(
          videoUrl != null || imageUrl != null,
          '_OfferMedia needs at least one of videoUrl or imageUrl',
        );

  /// YouTube or Google Drive URL — shown as a tappable player thumbnail.
  final String? videoUrl;

  /// Fallback static image URL (Cloudinary, etc.).
  final String? imageUrl;

  final String title;

  @override
  Widget build(BuildContext context) {
    // Video takes priority: show the tappable thumbnail.
    final video = videoUrl;
    if (video != null && video.isNotEmpty) {
      return VideoThumbnail(url: video, title: title);
    }
    // Static image fallback.
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: AdaptiveImage(imageUrl: imageUrl!, fit: BoxFit.cover),
    );
  }
}
