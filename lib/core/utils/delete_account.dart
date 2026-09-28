import 'package:flutter/material.dart';

import '../../config/feature_custom_widgets/custom_dialog.dart';
import '../constants/index.dart';
import '../extensions/index.dart';
import 'url_launcher_util.dart';

/// Confirms, then sends the user to the web account-deletion page.
///
/// Both stores require this entry point and they require different halves of
/// it. Apple's guideline 5.1.1(v) demands the option be **initiated inside the
/// app** and — where the flow finishes on the web, as it does here — that the
/// app link "directly to the page where they can complete the process", not to
/// a site root the reviewer then has to navigate. Google additionally requires
/// the same page to be reachable from a browser without the app installed,
/// which it is. A logout that wipes local storage does not satisfy either: the
/// account, enrolments, posts and reviews all survive it.
///
/// Deletion itself is deliberately NOT performed in-app. There is no
/// `DELETE /students/me` — `docs/student_api.md` exposes only `GET` and
/// `PATCH` — and the web flow confirms ownership by emailing a link, which is
/// a stronger check than a bearer token on an already-unlocked phone. If the
/// endpoint ever lands, this should become a real in-app call and the dialog
/// can stay exactly as it reads.
///
/// The confirmation is not ceremony: the tap leaves the app for a browser, and
/// an unexplained hand-off to a page titled "Delete my account" is alarming in
/// a way that costs support tickets.
Future<void> openDeleteAccount(BuildContext context) async {
  final colors = context.colors;

  // `showDialog` directly, not `CustomDialog.show`, because the button
  // callbacks need the DIALOG's context to pop. Closing over the context
  // passed into this function pops go_router's page instead of the dialog —
  // "You have popped the last page off of the stack" — since that context sits
  // below the dialog route, under the router's Navigator.
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => CustomDialog(
      icon: Icons.delete_forever_rounded,
      iconColor: colors.error,
      title: 'Delete your account?',
      description:
          'This permanently removes your account and personal data, including '
          'your enrolments, progress and certificates. It cannot be undone.\n\n'
          "You'll finish on our website — we email you a confirmation link to "
          "prove it's really you.",
      primaryButtonText: 'Continue',
      secondaryButtonText: 'Cancel',
      onPrimaryPressed: () => Navigator.of(dialogContext).pop(true),
      onSecondaryPressed: () => Navigator.of(dialogContext).pop(false),
    ),
  );

  // A barrier tap returns null, which is a cancel like any other.
  if (confirmed != true) return;

  // Opened only after the dialog has closed, so the browser hand-off never
  // races the pop and nothing is left stranded on the way back.
  final opened = await openExternalUrl(AppConstants.deleteAccountUrl);
  if (!opened && context.mounted) {
    context.showSnackBar("Couldn't open the deletion page", isError: true);
  }
}
