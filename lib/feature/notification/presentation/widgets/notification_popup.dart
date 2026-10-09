import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';
import '../../services/index.dart';

/// What a notification with nowhere to navigate opens instead: its picture at
/// full width, the message under it, and a Close button.
///
/// This is the destination for an admin broadcast ("Get 30% discount…") — it
/// points at no screen, so until this existed tapping one did nothing at all.
///
/// Always loads `GET /notifications/:id`: a push tap carries only the id, and
/// a list row may predate an image the admin attached. [initial] (the list row)
/// is drawn straight away so the popup never opens on a spinner when the
/// content is already in hand.
class NotificationPopup extends StatefulWidget {
  const NotificationPopup({super.key, required this.id, this.initial});

  final int id;
  final NotificationModel? initial;

  static Future<void> show(
    BuildContext context, {
    required int id,
    NotificationModel? initial,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => NotificationPopup(id: id, initial: initial),
    );
  }

  @override
  State<NotificationPopup> createState() => _NotificationPopupState();
}

class _NotificationPopupState extends State<NotificationPopup> {
  late NotificationModel? _notification = widget.initial;
  Failure? _failure;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failure = null;
    });
    final result = await locator<NotificationService>().fetchNotification(
      widget.id,
    );
    if (!mounted) return;
    result.when(
      success: (notification) => setState(() {
        _notification = notification;
        _loading = false;
      }),
      failure: (failure) => setState(() {
        _failure = failure;
        _loading = false;
      }),
    );
    // Opening it is reading it — the badge shouldn't keep counting something
    // the student is looking at.
    if (result.isSuccess) {
      locator<NotificationCubit>().markAsRead(widget.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final notification = _notification;
    return Dialog(
      backgroundColor: colors.surface,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingLg,
        vertical: AppConstants.spacingXl,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.radius * 1.5),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppConstants.spacingLg,
                AppConstants.spacingMd,
                AppConstants.spacingLg,
                AppConstants.spacingMd,
              ),
              child: Text(
                'Notification',
                textAlign: TextAlign.center,
                style: context.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            // The picture and message scroll together; the title and Close
            // stay put, so a tall poster can never push the way out off screen.
            Flexible(
              child: SingleChildScrollView(
                child: notification != null
                    ? _Content(notification: notification)
                    : _loading
                    ? const Padding(
                        padding: EdgeInsets.all(AppConstants.spacingXl),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : _LoadError(failure: _failure, onRetry: _load),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppConstants.spacingLg),
              child: CustomButton(
                text: 'Close',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.notification});

  final NotificationModel notification;

  @override
  Widget build(BuildContext context) {
    final imageUrl = notification.imageUrl;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (imageUrl != null)
          // Edge to edge, at the image's own aspect ratio — an offer poster
          // cropped to a fixed box loses exactly the text it was made for.
          Image.network(
            imageUrl,
            fit: BoxFit.fitWidth,
            loadingBuilder: (_, child, progress) => progress == null
                ? child
                : const ShimmerBox(
                    width: double.infinity,
                    height: 200,
                    borderRadius: BorderRadius.zero,
                  ),
            // A broken image must not cost the student the message under it.
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        if (notification.message.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppConstants.spacingLg,
              AppConstants.spacingMd,
              AppConstants.spacingLg,
              0,
            ),
            child: SelectableText(
              notification.message.trim(),
              textAlign: TextAlign.center,
              style: context.textTheme.bodyLarge?.copyWith(height: 1.45),
            ),
          ),
      ],
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.failure, required this.onRetry});

  final Failure? failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingLg,
        vertical: AppConstants.spacingMd,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            failure?.displayMessage ?? "Couldn't load this notification",
            textAlign: TextAlign.center,
            style: context.textTheme.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    );
  }
}
