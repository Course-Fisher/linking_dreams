import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/index.dart';
import '../../core/extensions/index.dart';
import 'shimmer_box.dart';

/// A tappable rounded preview of a bill / payment-proof / invoice image —
/// shows the network image at full width with a shimmer placeholder while
/// loading, a "View" action that opens it full-screen (zoomable, so a student
/// can read the amount / reference number on their proof), and a "Download"
/// action that hands the (signed, time-limited) URL off to the OS.
///
/// Shared across the course-detail bill sheet and the standalone transaction
/// screen — anywhere a `PaymentTransactionModel`'s `paymentProofUrl` /
/// `billImage` / `invoiceImage` needs to be shown.
class BillImagePreview extends StatelessWidget {
  const BillImagePreview({super.key, required this.url, required this.title});

  final String url;

  /// Not rendered directly — kept for callers that want it for a section
  /// label above the preview (see `_PaymentDetailsCard`).
  final String title;

  void _openFullScreen(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) => Dialog.fullscreen(
        child: Stack(
          children: [
            InteractiveViewer(
              child: Center(
                child: Image.network(
                  url,
                  fit: BoxFit.contain,
                  loadingBuilder: (_, child, progress) => progress == null
                      ? child
                      : const Center(child: CircularProgressIndicator()),
                  errorBuilder: (_, _, _) =>
                      const Center(child: Icon(Icons.broken_image_outlined)),
                ),
              ),
            ),
            Positioned(
              top: 0,
              right: 0,
              child: SafeArea(
                child: IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                  style: IconButton.styleFrom(backgroundColor: Colors.black54),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _downloadOrOpen(BuildContext context) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        context.showSnackBar('Could not launch URL to download bill image');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      children: [
        GestureDetector(
          onTap: () => _openFullScreen(context),
          child: Container(
            // A bill is a document, not a picture: `contain` on a neutral mat
            // keeps the whole of it readable, where `cover` crops away exactly
            // the amounts and dates the student opened this to check.
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(AppConstants.radius),
              border: Border.all(color: colors.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: Image.network(
              url,
              width: double.infinity,
              height: 180,
              fit: BoxFit.contain,
              loadingBuilder: (_, child, progress) => progress == null
                  ? child
                  : SizedBox(
                      height: 180,
                      child: ShimmerBox(
                        borderRadius: BorderRadius.circular(
                          AppConstants.radius,
                        ),
                      ),
                    ),
              errorBuilder: (_, _, _) => Container(
                height: 180,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(AppConstants.radius),
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.broken_image_outlined,
                        color: colors.onSurfaceVariant,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Could not load image',
                        style: context.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppConstants.spacingSm),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _openFullScreen(context),
                icon: const Icon(Icons.visibility_outlined, size: 16),
                label: const Text('View'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
            const SizedBox(width: AppConstants.spacingSm),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: () => _downloadOrOpen(context),
                icon: const Icon(Icons.download_rounded, size: 16),
                label: const Text('Download'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
