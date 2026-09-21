import 'package:flutter/material.dart';

import '../constants/index.dart';
import '../extensions/index.dart';
import 'url_launcher_util.dart';

/// Sends the user to the instructor signup page in their own browser.
///
/// Deliberately not an in-app WebView: signup ends in an email verification
/// link and, for Google signup, a Play-Services consent screen — both of which
/// leave the WebView (or are refused by Google inside one), stranding the user
/// on a dead page. The system browser also carries any dashboard session the
/// user already has.
Future<void> openInstructorSignup(BuildContext context) async {
  final opened = await openExternalUrl(AppConstants.instructorSignupUrl);
  if (!opened && context.mounted) {
    context.showSnackBar("Couldn't open the signup page", isError: true);
  }
}
