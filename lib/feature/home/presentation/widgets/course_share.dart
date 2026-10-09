import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';

/// Opens the system share sheet for [course].
///
/// [context] should belong to the tapped button: iPad anchors its share
/// popover to that widget's bounds, and throws without one.
Future<void> shareCourse(BuildContext context, CourseModel course) async {
  final box = context.findRenderObject() as RenderBox?;
  final origin = box != null && box.hasSize
      ? box.localToGlobal(Offset.zero) & box.size
      : null;
  try {
    await SharePlus.instance.share(
      ShareParams(
        text: courseShareText(course),
        subject: course.title,
        sharePositionOrigin: origin,
      ),
    );
  } on MissingPluginException catch (e, st) {
    // The app binary predates the share_plus plugin: a hot reload/restart
    // after adding it doesn't register native code. A full rebuild does.
    AppLogger.e(
      'Share plugin not registered',
      name: 'SHARE',
      error: e,
      stackTrace: st,
    );
    if (context.mounted) {
      context.showSnackBar(
        'Sharing needs an app update. Please reinstall the app.',
        isError: true,
      );
    }
  } catch (e, st) {
    AppLogger.e('Share sheet failed', name: 'SHARE', error: e, stackTrace: st);
    if (context.mounted) {
      context.showSnackBar("Couldn't open sharing", isError: true);
    }
  }
}

/// The message body: title, tagline, price and where to get the app.
String courseShareText(CourseModel course) {
  final subtitle = course.subtitle?.trim();
  final teacher = course.teacher?.name.trim();
  final price = course.isFree
      ? 'Free'
      : switch (course.displayPrice) {
          final p? => 'Rs. ${p.toStringAsFixed(0)}',
          null => null,
        };
  final link = course.shareUrl?.trim();
  return [
    'Check out "${course.title.trim()}" on ${AppConstants.appName}!',
    if (subtitle != null && subtitle.isNotEmpty) subtitle,
    if (teacher != null && teacher.isNotEmpty) 'By $teacher',
    ?price,
    // The course's own public page first; the store link is the fallback for
    // a payload that doesn't carry one.
    if (link != null && link.isNotEmpty) link,
    'Get the app: ${AppConstants.playStoreUrl}',
  ].join('\n\n');
}
