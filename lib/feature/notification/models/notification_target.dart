/// Where a notification points, as computed **by the server**.
///
/// The API returns two derived fields on every notification — `target`
/// (`{ type, id, courseId }`) and `deepLink` (`linkingdreams://module/88?courseId=12`)
/// — and the app must use those rather than deriving a destination from
/// `type` + `relatedId` itself. The mapping is deliberately not guessable:
///
///  * `quiz_passed` carries a *quiz* id in `relatedId`, but there is no quiz
///    screen, so its target resolves to the **course**.
///  * `transaction_completed` targets the **course**, while
///    `transaction_initiated` targets the transaction. (The app overrides this
///    one — a completed payment opens its receipt. It is the single
///    type-driven exception; see `NotificationDeepLink`.)
///  * The raw `targetType` / `targetCourseId` **columns** on the row are null
///    for everything except `class_cancelled` — the effective target comes from
///    a server-side fallback table.
///
/// It already drifted once server-side and was fixed centrally; a second copy
/// of that table living in the app is exactly what this type exists to prevent.
library;

/// The screen kinds the backend can point a notification at.
///
/// Parsed leniently — an unrecognised value becomes [unknown] so a target the
/// server adds after this build shipped degrades to "open the list" instead of
/// throwing.
enum NotificationTargetType {
  course('course'),
  module('module'),
  lesson('lesson'),
  transaction('transaction'),
  certificate('certificate'),
  assignment('assignment'),
  qaQuestion('qa_question'),
  forumThread('forum_thread'),

  /// A course's chat room. `id` is the **course** id.
  chat('chat'),
  profile('profile'),
  unknown('unknown');

  const NotificationTargetType(this.wire);

  /// The value the API sends in `target.type` / the FCM `data.targetType`, and
  /// the host segment of a `linkingdreams://` deep link.
  final String wire;

  static NotificationTargetType fromWire(String? value) {
    if (value == null || value.isEmpty) return NotificationTargetType.unknown;
    for (final type in NotificationTargetType.values) {
      if (type.wire == value) return type;
    }
    return NotificationTargetType.unknown;
  }

  /// Whether this kind of target can only be opened *inside* a course.
  ///
  /// These screens don't exist on their own — the lesson player, the module
  /// player and the assignment tabs all live in the course shell — so without a
  /// `courseId` the app has nowhere to go, however well-formed the target is.
  /// That is what a `lesson` target lacking `?courseId=` runs into.
  bool get needsCourseContext => const {
    NotificationTargetType.module,
    NotificationTargetType.lesson,
    NotificationTargetType.assignment,
    NotificationTargetType.qaQuestion,
  }.contains(this);
}

/// A resolved destination: what to open, which record, and the course it lives
/// inside when it's nested in one.
class NotificationTarget {
  const NotificationTarget({
    required this.type,
    required this.rawType,
    this.id,
    this.courseId,
    this.tab,
    this.itemId,
  });

  final NotificationTargetType type;

  /// The exact string the server sent, kept for logging an [unknown] target.
  final String rawType;

  /// The id of the target record. Absent for a bare `profile` link.
  final int? id;

  /// The course this target is nested inside, when the server knows one. Only
  /// `course` targets legitimately lack it.
  final int? courseId;

  /// For a `module` target, the class tab to open: `notes`, `resources`,
  /// `assignments` or `announcements`. Null opens the class as-is.
  final String? tab;

  /// The note / resource / assignment / announcement inside [tab] to bring
  /// into view.
  final int? itemId;

  /// The class tabs a target may name, normalised; anything else is dropped.
  static String? _normaliseTab(Object? value) {
    final tab = value?.toString().trim().toLowerCase();
    return const {
          'notes',
          'resources',
          'assignments',
          'announcements',
        }.contains(tab)
        ? tab
        : null;
  }

  /// The app's URL scheme (payment-return flow uses the same one). The docs
  /// have spelled it both ways over revisions, so [schemes] accepts either.
  ///
  /// **No underscore.** App Store Connect rejects an upload whose scheme isn't
  /// RFC1738-shaped, so iOS registers `linkingdreams` only; Android claims both.
  static const String scheme = 'linkingdreams';

  /// Accepted spellings of [scheme] — the screen-mapping doc writes
  /// `linkingdreams://` while the payment-return flow originally registered
  /// `linking_dreams://`. The parser tolerates both rather than betting on
  /// which one the backend actually mints, and the underscored form stays
  /// accepted for links minted before the rename.
  ///
  /// `coursefisher` is what the backend mints for newer types (`chat_message`
  /// arrives as `coursefisher://chat/12?courseId=12`).
  static const List<String> schemes = [
    'linkingdreams',
    'linking_dreams',
    'coursefisher',
  ];

  /// Whether this target names a screen this build can actually open. False for
  /// [NotificationTargetType.unknown] and for a target with no id (other than
  /// `profile`, which needs none).
  bool get isResolvable =>
      type != NotificationTargetType.unknown &&
      (id != null || type == NotificationTargetType.profile);

  /// Parses the `target` object on a notification row.
  static NotificationTarget? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final rawType = json['type'] as String? ?? '';
    if (rawType.isEmpty) return null;
    return NotificationTarget(
      type: NotificationTargetType.fromWire(rawType),
      rawType: rawType,
      id: _asInt(json['id']),
      courseId: _asInt(json['courseId']),
      tab: _normaliseTab(json['tab']),
      itemId: _asInt(json['itemId']),
    );
  }

  /// The target of a `GET /notifications` row. The server carries it as a
  /// `target` object, as flat `targetType`/`targetId`/`courseId`/`tab`/
  /// `itemId` fields, and as `deepLink` — whichever is present is used, in
  /// that order, and a missing `tab`/`itemId`/`courseId` is filled from the
  /// others.
  static NotificationTarget? fromNotificationJson(Map<String, dynamic> json) {
    final candidates = [
      fromJson(json['target']),
      if (json['targetType'] != null) fromPushData(json),
      tryParseDeepLink(json['deepLink']?.toString()),
    ].whereType<NotificationTarget>().toList();
    if (candidates.isEmpty) return null;
    var target = candidates.first;
    for (final other in candidates.skip(1)) {
      target = target._fillFrom(other);
    }
    return target;
  }

  /// This target with any field it lacks taken from [other], when [other]
  /// points at the same thing.
  NotificationTarget _fillFrom(NotificationTarget other) {
    if (other.type != type || (id != null && other.id != null && other.id != id)) {
      return this;
    }
    return NotificationTarget(
      type: type,
      rawType: rawType,
      id: id ?? other.id,
      courseId: courseId ?? other.courseId,
      tab: tab ?? other.tab,
      itemId: itemId ?? other.itemId,
    );
  }

  /// Rebuilds a target from a `linkingdreams://{type}/{id}?courseId={n}` URL.
  ///
  /// **FCM-only.** Per the screen-mapping doc, `deepLink` exists for the push
  /// consumer; in-app rows are routed from their `target` object and never
  /// touch this. It backs [fromPushData] when a push lacks the explicit
  /// `targetType`/`targetId` fields, and externally-opened URLs.
  ///
  /// **`Uri.parse` cannot be handed a legacy URL whole.** RFC 3986 allows only
  /// letters, digits, `+`, `-` and `.` in a scheme, so the underscore in the
  /// old `linking_dreams` spelling makes the string an invalid URI and
  /// `Uri.tryParse` returns null for every link minted that way — which is
  /// also why App Store Connect refuses to register it. (Android and iOS are
  /// both lenient enough at *runtime*, which is why it worked as an app link
  /// until upload.) So the prefix is stripped by hand and the remainder — a
  /// plain relative reference — is what gets parsed; that keeps both spellings
  /// working here regardless.
  static NotificationTarget? tryParseDeepLink(String? url) {
    if (url == null) return null;
    var raw = url.trim();
    if (raw.isEmpty) return null;

    final lower = raw.toLowerCase();
    for (final s in schemes) {
      if (lower.startsWith('$s://')) {
        raw = raw.substring(s.length + 3);
        break;
      }
      if (lower.startsWith('$s:')) {
        raw = raw.substring(s.length + 1);
        break;
      }
    }

    final uri = Uri.tryParse(raw);
    if (uri == null) return null;
    // Anything still carrying a scheme belongs to some other app.
    if (uri.hasScheme) return null;

    // With the prefix gone the target type is the first path segment. (A host
    // only survives if the value arrived scheme-relative, e.g. `//module/88`.)
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    final rawType = uri.host.isNotEmpty
        ? uri.host
        : (segments.isNotEmpty ? segments.removeAt(0) : '');
    if (rawType.isEmpty) return null;

    return NotificationTarget(
      type: NotificationTargetType.fromWire(rawType),
      rawType: rawType,
      id: segments.isEmpty ? null : int.tryParse(segments.first),
      courseId: _asInt(uri.queryParameters['courseId']),
      tab: _normaliseTab(uri.queryParameters['tab']),
      itemId: _asInt(uri.queryParameters['itemId']),
    );
  }

  /// Builds a target from an FCM `data` block, whose values are **all strings**
  /// (an FCM constraint). Prefers the explicit `targetType`/`targetId` fields
  /// and falls back to parsing `deepLink`.
  ///
  /// Returns null when the push carries no destination at all — the tap should
  /// then just open the notification list.
  static NotificationTarget? fromPushData(Map<String, dynamic> data) {
    final rawType = data['targetType']?.toString();
    final fromLink = tryParseDeepLink(data['deepLink']?.toString());
    if (rawType != null && rawType.isNotEmpty) {
      final target = NotificationTarget(
        type: NotificationTargetType.fromWire(rawType),
        rawType: rawType,
        id: _asInt(data['targetId']),
        courseId: _asInt(data['courseId'] ?? data['targetCourseId']),
        tab: _normaliseTab(data['tab']),
        itemId: _asInt(data['itemId']),
      );
      return fromLink == null ? target : target._fillFrom(fromLink);
    }
    return fromLink;
  }

  /// Accepts the numeric forms all three transports use: a real number from
  /// REST/SSE JSON, and a decimal string from an FCM `data` block.
  static int? _asInt(Object? value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  @override
  String toString() =>
      'NotificationTarget($rawType, id: $id, courseId: $courseId'
      '${tab == null ? '' : ', tab: $tab'}'
      '${itemId == null ? '' : ', itemId: $itemId'})';
}
