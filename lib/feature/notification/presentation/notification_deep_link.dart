import '../../../config/index.dart';
import '../../../core/index.dart';
import '../models/index.dart';

/// One screen to open, resolved from a notification target.
class _Destination {
  const _Destination(
    this.name, {
    this.pathParameters = const {},
    this.queryParameters = const {},
    this.isTab = false,
  });

  final String name;
  final Map<String, String> pathParameters;
  final Map<String, String> queryParameters;

  /// Tab-shell branches are switched to with `go`; pushing one would stack a
  /// second copy of the whole shell on top of itself.
  final bool isTab;
}

/// Turns a server-computed [NotificationTarget] into an actual navigation.
///
/// This is the **only** place the app decides where a notification goes, and it
/// switches on `target.type` — never on the notification's `type` or
/// `relatedId`. The backend already owns that mapping (and it isn't guessable:
/// `quiz_passed` lands on a course, `transaction_completed` lands on a course
/// while `transaction_initiated` lands on a transaction), so re-deriving it
/// here would be a second copy waiting to drift.
///
/// Navigation goes through [AppRouter.router] rather than a `BuildContext` so
/// the same call works from a widget tap *and* from a push tap that arrives
/// before any notification screen is mounted — including the one that launched
/// the app from a terminated state.
///
/// [canOpen] and [openTarget] are both answered by the same [_resolve], so the
/// chevron on a list row can never promise a destination the tap won't deliver.
/// Every entry point returns whether it actually navigated; `false` means the
/// caller should fall back to the notification list.
abstract final class NotificationDeepLink {
  const NotificationDeepLink._();

  /// Log tag for the whole tap→navigation trace. Pairs with `NOTIFY-RAW`, which
  /// reports the same payloads as they *arrive*; grep `NOTIFY` for both.
  static const String _tag = 'NOTIFY';
  static const String _scheme = NotificationTarget.scheme;

  /// Whether tapping this target will actually go somewhere. Drives the chevron
  /// on a list row.
  static bool canOpen(NotificationTarget? target) => _resolve(target) != null;

  /// Plain-English account of where [target] goes, or why it goes nowhere.
  ///
  /// Written for the debug inspector (long-press a notification row) so the
  /// answer to "why did this tap do nothing?" is on screen instead of buried in
  /// a log — and phrased so it can be pasted straight to whoever owns the API.
  static String describe(NotificationTarget? target) {
    if (target == null) {
      return 'No target — the server sent neither `target` nor `deepLink`, so '
          'this notification has no destination. Tapping it only marks it read.';
    }
    final destination = _resolve(target);
    if (destination != null) {
      final params = {
        ...destination.pathParameters,
        ...destination.queryParameters,
      };
      return 'Opens "${destination.name}"${params.isEmpty ? '' : ' $params'}.';
    }
    if (target.type == NotificationTargetType.unknown) {
      return 'Target type "${target.rawType}" is one this app build has no '
          'screen for, and it carries no courseId to fall back to.';
    }
    if (target.type.needsCourseContext && target.courseId == null) {
      return 'Cannot open: a "${target.rawType}" target needs a courseId. '
          'Those screens only exist inside a course, so there is nowhere to '
          'navigate. The API should append "?courseId=" to this deep link.';
    }
    return 'Cannot open: no screen exists for a "${target.rawType}" target '
        'and there is no courseId to fall back to.';
  }

  /// Opens what an in-app notification row points at.
  static bool open(NotificationModel notification) {
    // The payload as it stood at tap time, so a report never depends on
    // scrolling back to whenever the row was fetched.
    AppLogger.i(
      'TAP row #${notification.id} ${notification.rawType}\n'
      '  relatedId: ${notification.relatedId}\n'
      '  target:    ${notification.target ?? '— (absent)'}\n'
      '  deepLink:  ${notification.deepLink ?? '— (absent)'}',
      name: _tag,
    );
    final target = notification.target;
    if (target == null) {
      AppLogger.e('  → NO NAVIGATION. ${describe(null)}', name: _tag);
      return false;
    }
    return openTarget(target);
  }

  /// Opens what a tapped push points at, from its FCM `data` block.
  static bool openPush(Map<String, dynamic> data) {
    // Dump the block verbatim: a field the backend renamed, or an id that
    // arrived as something other than a string, shows up here and nowhere else.
    AppLogger.i(
      'TAP push ${data['type'] ?? '?'}\n'
      '  data: $data\n'
      '  notificationId=${data['notificationId']} '
      'targetType=${data['targetType']} targetId=${data['targetId']} '
      'courseId=${data['courseId']}\n'
      '  deepLink: ${data['deepLink'] ?? '— (absent)'}',
      name: _tag,
    );
    final target = NotificationTarget.fromPushData(data);
    if (target == null) {
      AppLogger.e(
        '  → NO NAVIGATION. The push carried neither targetType/targetId nor a '
        'deepLink, so there is no destination. Opening the list.',
        name: _tag,
      );
      return false;
    }
    return openTarget(target);
  }

  /// Opens a `linking_dreams://…` URL. Returns false for a URL this build has
  /// no screen for, or one belonging to another scheme.
  static bool openUrl(String? url) {
    AppLogger.i('TAP url $url', name: _tag);
    final target = NotificationTarget.tryParseDeepLink(url);
    if (target == null) {
      AppLogger.e('  → NO NAVIGATION. Not a $_scheme URL.', name: _tag);
      return false;
    }
    return openTarget(target);
  }

  /// Navigates to [target], logging the decision either way.
  ///
  /// Success is logged as loudly as failure on purpose: when a tap lands
  /// somewhere unexpected, "it did navigate, just to the wrong screen" and "it
  /// never navigated" look identical from the outside.
  static bool openTarget(NotificationTarget target) {
    final destination = _resolve(target);
    if (destination == null) {
      AppLogger.e(
        '  → NO NAVIGATION for $target\n'
        '    ${describe(target)}',
        name: _tag,
      );
      return false;
    }
    AppLogger.i(
      '  → ${destination.isTab ? 'go' : 'push'} "${destination.name}"'
      '${destination.pathParameters.isEmpty ? '' : ' path=${destination.pathParameters}'}'
      '${destination.queryParameters.isEmpty ? '' : ' query=${destination.queryParameters}'}'
      '  [from $target]',
      name: _tag,
    );
    if (destination.isTab) {
      AppRouter.router.goNamed(destination.name);
    } else {
      AppRouter.router.pushNamed(
        destination.name,
        pathParameters: destination.pathParameters,
        queryParameters: destination.queryParameters,
      );
    }
    return true;
  }

  /// The mapping itself — pure, so it can answer [canOpen] too.
  ///
  /// Anything nested inside a course (`module`, `lesson`, `assignment`, and a
  /// `qa_question`/`certificate` that names one) needs `courseId`: those screens
  /// only exist inside the course shell. When the specific screen can't be
  /// reached the course itself is the fallback — it's where every one of these
  /// things is actually readable, and it beats a tap that does nothing. Only a
  /// target with no course context at all resolves to null.
  static _Destination? _resolve(NotificationTarget? target) {
    if (target == null) return null;
    final id = target.id;
    final courseId = target.courseId;

    switch (target.type) {
      case NotificationTargetType.course:
        // A course target's own id *is* the course.
        final course = id ?? courseId;
        if (course == null) return null;
        return _Destination(
          AppRoutes.courseDetail,
          pathParameters: {'id': '$course'},
        );

      // Live-class modules and their assignments/notes/resources/announcements
      // live inside the course player, opened on the right class when we know
      // which one.
      case NotificationTargetType.module:
        if (courseId == null) return null;
        return _Destination(
          AppRoutes.learn,
          pathParameters: {'courseId': '$courseId'},
          queryParameters: {if (id != null) 'moduleId': '$id'},
        );

      case NotificationTargetType.assignment:
        if (courseId == null) return null;
        return _Destination(
          AppRoutes.learn,
          pathParameters: {'courseId': '$courseId'},
        );

      // A lesson target carries no section id, and `lessonDetail` needs one,
      // so the course player is as close as the app can get. Per the screen-
      // mapping doc no student-facing type currently produces `lesson`
      // (announcements resolve to `course`) — handled anyway since the field
      // can carry it.
      case NotificationTargetType.lesson:
        if (courseId == null) return null;
        return _Destination(
          AppRoutes.learn,
          pathParameters: {'courseId': '$courseId'},
        );

      case NotificationTargetType.forumThread:
        if (id == null) return _course(courseId);
        return _Destination(
          AppRoutes.forumThread,
          pathParameters: {'id': '$id'},
        );

      case NotificationTargetType.profile:
        // Needs no id — the profile is always the caller's own.
        return const _Destination(AppRoutes.profile, isTab: true);

      // No dedicated Q&A screen yet; the question is read on its course.
      case NotificationTargetType.qaQuestion:
        return _course(courseId);

      // No certificate viewer yet. My Learning is where a finished course and
      // its certificate are found.
      case NotificationTargetType.certificate:
        return _course(courseId) ??
            const _Destination(AppRoutes.myLearning, isTab: true);

      // `transaction_initiated` / `refund_approved` / `refund_rejected`.
      // `target.id` is the order id; per the screen-mapping doc courseId is
      // always null for this target, so the id is the only way in.
      case NotificationTargetType.transaction:
        if (id == null) return _course(courseId);
        return _Destination(
          AppRoutes.transactionDetail,
          pathParameters: {'id': '$id'},
        );

      case NotificationTargetType.unknown:
        return _course(courseId);
    }
  }

  /// The course shell, when the target knows which course it belongs to.
  static _Destination? _course(int? courseId) => courseId == null
      ? null
      : _Destination(
          AppRoutes.courseDetail,
          pathParameters: {'id': '$courseId'},
        );

  /// The path the app is actually showing.
  ///
  /// Read from the router, not from a `BuildContext`: `GoRouterState.of` gives
  /// the match for the *calling* subtree, so asking from inside the tab shell
  /// reports the shell's branch even when a top-level route (the notifications
  /// list included) is stacked on top of it.
  static String get currentLocation =>
      AppRouter.router.routerDelegate.currentConfiguration.uri.path;
}
