import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../data/index.dart';
import '../../models/index.dart';
import 'advertisement_card.dart';

/// Shows a `type: "popup"` ad over [child] when the screen opens.
///
/// * Picks the first popup that targets [screen] (course-pinned ones first)
///   and whose `frequency` allows another showing on this phone.
/// * The close X appears after the ad's `closeDelaySeconds`.
/// * Tapping the creative follows the ad (`linkUrl`, else its course).
/// * At most one popup per mount, and never while another route is on top.
class AdPopupHost extends StatefulWidget {
  const AdPopupHost({
    super.key,
    required this.screen,
    this.courseId,
    required this.child,
  });

  final AdScreen screen;
  final int? courseId;
  final Widget child;

  @override
  State<AdPopupHost> createState() => _AdPopupHostState();
}

class _AdPopupHostState extends State<AdPopupHost> {
  bool _done = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_maybeShow()));
  }

  Future<void> _maybeShow() async {
    if (_done || !locator.isRegistered<AdvertisementCubit>()) return;
    _done = true;
    final cubit = locator<AdvertisementCubit>();
    try {
      await cubit.ensureLoadedForScreen(widget.screen);
    } catch (e) {
      AppLogger.e('Popup ads load failed: $e', name: 'ADS');
      return;
    }
    if (!mounted) return;

    final store = locator.isRegistered<PopupFrequencyStore>()
        ? locator<PopupFrequencyStore>()
        : null;
    if (store == null) return;

    AdvertisementModel? pick;
    for (final ad in cubit.state.popupsFor(
      widget.screen,
      courseId: widget.courseId,
    )) {
      if (await store.isDue(ad)) {
        pick = ad;
        break;
      }
    }
    if (pick == null || !mounted) return;
    // Don't cover a sheet or page the user has since opened.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;

    await store.markShown(pick);
    if (!mounted) return;
    await showAdPopup(context, pick);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The popup itself. Exposed for previews and tests.
Future<void> showAdPopup(BuildContext context, AdvertisementModel ad) {
  return showDialog<void>(
    context: context,
    // Outside taps don't dismiss before the close X is offered.
    barrierDismissible: ad.closeDelaySeconds == 0,
    builder: (_) => _AdPopupDialog(ad: ad),
  );
}

class _AdPopupDialog extends StatefulWidget {
  const _AdPopupDialog({required this.ad});

  final AdvertisementModel ad;

  @override
  State<_AdPopupDialog> createState() => _AdPopupDialogState();
}

class _AdPopupDialogState extends State<_AdPopupDialog> {
  Timer? _tick;
  late int _remaining = widget.ad.closeDelaySeconds;

  @override
  void initState() {
    super.initState();
    if (_remaining > 0) {
      _tick = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        setState(() => _remaining--);
        if (_remaining <= 0) t.cancel();
      });
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _open() async {
    final navigator = Navigator.of(context);
    final router = context;
    // Close first, then follow, so the target isn't opened under the dialog.
    navigator.pop();
    if (router.mounted) await openAdvertisementTarget(router, widget.ad);
  }

  @override
  Widget build(BuildContext context) {
    final ad = widget.ad;
    final colors = Theme.of(context).colorScheme;
    final canClose = _remaining <= 0;

    return PopScope(
      canPop: canClose,
      child: Dialog(
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.all(AppConstants.spacingLg),
        child: Stack(
          children: [
            Semantics(
              button: true,
              label: 'Sponsored: ${ad.title.isEmpty ? 'advertisement' : ad.title}',
              child: InkWell(
                onTap: _open,
                child: ad.hasImage
                    ? AdaptiveImage(
                        imageUrl: ad.imageUrl,
                        width: double.infinity,
                        fit: BoxFit.contain,
                        borderRadius: BorderRadius.zero,
                        semanticLabel: ad.title,
                      )
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppConstants.spacingLg,
                          AppConstants.spacingXl * 1.5,
                          AppConstants.spacingLg,
                          AppConstants.spacingLg,
                        ),
                        child: Text(
                          ad.title,
                          style: Theme.of(context).textTheme.titleLarge,
                          textAlign: TextAlign.center,
                        ),
                      ),
              ),
            ),
            const Positioned(
              top: AppConstants.spacingSm,
              left: AppConstants.spacingSm,
              child: SponsoredTag(),
            ),
            Positioned(
              top: AppConstants.spacingXs,
              right: AppConstants.spacingXs,
              child: canClose
                  ? IconButton.filledTonal(
                      tooltip: 'Close',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.of(context).pop(),
                    )
                  : Container(
                      margin: const EdgeInsets.all(AppConstants.spacingSm),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppConstants.spacingSm,
                        vertical: AppConstants.spacingXs,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surface.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$_remaining',
                        semanticsLabel: 'Close available in $_remaining seconds',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
