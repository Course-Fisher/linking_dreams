import 'package:flutter/material.dart';
import 'package:linking_dreams/core/constants/app_constants.dart';
import 'package:linking_dreams/config/theme/app_colors.dart';

import 'confetti_burst.dart';
import 'custom_button.dart';

/// A premium "moment of delight" for a completed action (payment verified, free
/// enrolment, etc.): a [ConfettiBurst] rains from the top of the screen while a
/// success card springs in with an animated tick.
///
/// The confetti lives in the [Overlay] above the barrier so it plays over the
/// whole screen, and cleans itself up when it finishes. Awaiting the returned
/// future resolves when the card is dismissed (via the CTA or a barrier tap).
///
/// Reduce-motion is honoured downstream — the confetti renders nothing and the
/// card skips its spring.
Future<void> showSuccessCelebration(
  BuildContext context, {
  required String title,
  required String message,
  String ctaLabel = 'Start learning',
  VoidCallback? onCta,
}) {
  final overlay = Overlay.of(context, rootOverlay: true);
  var removed = false;
  late final OverlayEntry entry;
  void removeConfetti() {
    if (removed) return;
    removed = true;
    entry.remove();
  }

  entry = OverlayEntry(
    builder: (_) =>
        Positioned.fill(child: ConfettiBurst(onComplete: removeConfetti)),
  );
  overlay.insert(entry);

  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (dialogContext) => _SuccessDialog(
      title: title,
      message: message,
      ctaLabel: ctaLabel,
      onCta: onCta,
    ),
  ).whenComplete(removeConfetti);
}

class _SuccessDialog extends StatefulWidget {
  const _SuccessDialog({
    required this.title,
    required this.message,
    required this.ctaLabel,
    this.onCta,
  });

  final String title;
  final String message;
  final String ctaLabel;
  final VoidCallback? onCta;

  @override
  State<_SuccessDialog> createState() => _SuccessDialogState();
}

class _SuccessDialogState extends State<_SuccessDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );
  late final Animation<double> _badge = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.7, curve: Curves.elasticOut),
  );
  late final Animation<double> _fade = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.2, 1, curve: Curves.easeOut),
  );

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final success = AppColors.successColor(context);
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    final badge = Container(
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: success.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      child: Icon(Icons.check_rounded, size: 40, color: success),
    );

    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.radius * 1.5),
      ),
      elevation: 0,
      backgroundColor: theme.colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spacingLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            reduceMotion ? badge : ScaleTransition(scale: _badge, child: badge),
            const SizedBox(height: AppConstants.spacingMd),
            FadeTransition(
              opacity: reduceMotion ? const AlwaysStoppedAnimation(1) : _fade,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: AppConstants.spacingSm),
                  Text(
                    widget.message,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppConstants.spacingXl),
                  SizedBox(
                    width: double.infinity,
                    child: CustomButton(
                      text: widget.ctaLabel,
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onCta?.call();
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
