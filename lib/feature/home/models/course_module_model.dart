import '../../../core/constants/dev_mocks.dart';

/// The image/layout for a promo "offer" module (`type: "offer"`), e.g. "get
/// your first 2 live classes free".
class ModuleOfferData {
  const ModuleOfferData({this.image, this.layout, this.videoUrl});

  /// A static thumbnail / artwork image URL (Cloudinary, etc.).
  final String? image;

  /// Drives the call-to-action label — `info` renders an "Info" button.
  final String? layout;

  /// Optional YouTube or Google Drive video URL.
  ///
  /// When present the offer card hero becomes a tappable video thumbnail
  /// (YouTube IFrame or Drive WebView) instead of a static image.
  final String? videoUrl;

  /// Whether this offer has a playable video.
  bool get hasVideo => videoUrl != null && videoUrl!.trim().isNotEmpty;

  /// The button label for this offer: the layout key, title-cased.
  String get actionLabel {
    final raw = layout?.trim();
    if (raw == null || raw.isEmpty) return 'Learn more';
    return raw[0].toUpperCase() + raw.substring(1);
  }

  factory ModuleOfferData.fromJson(Map<String, dynamic> json) =>
      ModuleOfferData(
        image: json['image'] as String?,
        layout: json['layout'] as String?,
        videoUrl: json['videoUrl'] as String?,
      );
}

/// Tab labels for a flat `/modules` feed, in API order: promo cards read as
/// "Offer", everything else is numbered "DN" (compact, so a long cohort's tab
/// strip stays scannable).
///
/// Offers keep whatever position the backend gave them (first, middle, last)
/// and are skipped by the numbering, so the day count stays continuous —
/// `[offer, a, b]` → `Offer, D1, D2`; `[a, offer, b]` → `D1, Offer, D2`.
List<String> moduleTabLabels(List<CourseModuleModel> modules) {
  var day = 0;
  return [
    for (final m in modules)
      if (m.isOffer) 'Offer' else 'D${++day}',
  ];
}

/// The row created by `POST /courses/:courseId/modules/:moduleId/respond` when
/// a student acts on an offer card.
class ModuleOfferResponse {
  const ModuleOfferResponse({
    required this.id,
    this.moduleId,
    this.courseId,
    this.studentId,
    this.choiceId,
    this.createdAt,
  });

  final int id;
  final int? moduleId;
  final int? courseId;
  final String? studentId;

  /// Reserved for multi-choice offers; null for a plain acknowledgement.
  final int? choiceId;
  final DateTime? createdAt;

  factory ModuleOfferResponse.fromJson(Map<String, dynamic> json) =>
      ModuleOfferResponse(
        id: json['id'] as int? ?? 0,
        moduleId: json['moduleId'] as int?,
        courseId: json['courseId'] as int?,
        studentId: json['studentId']?.toString(),
        choiceId: json['choiceId'] as int?,
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      );
}

/// Lifecycle of a cohort [CourseModuleModel] (a live class).
enum ModuleStatus {
  /// Upcoming — not started yet; has a [CourseModuleModel.joinClassUrl].
  scheduled,

  /// Happening now.
  live,

  /// Finished — usually has a [CourseModuleModel.recordedClassUrl] to watch.
  completed,
  unknown;

  factory ModuleStatus.fromJson(String? value) => switch (value) {
    'scheduled' => ModuleStatus.scheduled,
    'live' => ModuleStatus.live,
    'completed' => ModuleStatus.completed,
    _ => ModuleStatus.unknown,
  };
}

/// A single course module from `GET /courses/:id/modules` — either a day of
/// cohort content (`type: "regular"`, an upcoming live class or a finished one
/// with a recording) or a promo/info card (`type: "offer"`) interleaved into
/// the same flat, API-ordered list.
///
/// Access is explicit: [isUnlocked] is the server's authoritative answer —
/// don't infer it from URLs or the sign-in state.
class CourseModuleModel {
  const CourseModuleModel({
    required this.id,
    required this.title,
    this.courseId,
    this.bundleId,
    this.description,
    this.order,
    this.type,
    this.offerData,
    this.joinClassUrl,
    this.recordedClassUrl,
    this.startTime,
    this.endTime,
    this.liveStartedAt,
    this.liveEndedAt,
    this.isPublished = true,
    this.status = ModuleStatus.unknown,
    this.isAdminCreated = false,
    this.isUnlocked = false,
    this.hasResponded,
  });

  final int id;
  final int? courseId;

  /// Legacy grouping key from the older bundled `/modules` response; unused
  /// now that the API returns a flat, already-ordered list.
  final int? bundleId;
  final String title;
  final String? description;
  final int? order;
  final String? type;

  /// Image/layout for a `type: "offer"` promo card.
  final ModuleOfferData? offerData;

  /// Live-class link (Google Meet) for a [ModuleStatus.scheduled]/[live] module.
  final String? joinClassUrl;

  /// Recording (YouTube) for a [ModuleStatus.completed] module.
  final String? recordedClassUrl;

  /// When the class is *scheduled* to run.
  final DateTime? startTime;
  final DateTime? endTime;

  /// When the class *actually* ran. The backend fills these as the class opens
  /// and closes, so a finished module can carry `liveEndedAt` with no
  /// `endTime` — read the schedule through [startsAt]/[endsAt], never these
  /// fields directly.
  final DateTime? liveStartedAt;
  final DateTime? liveEndedAt;

  /// The class's start/end as the student should see it: the real times once
  /// they exist, the planned ones until then.
  ///
  /// While [DevMocks.fakeClassSchedule] is on (debug builds only) a module the
  /// API sent no times for borrows a demo window, so the hero's time panel and
  /// countdown can be worked on ahead of the backend.
  DateTime? get startsAt =>
      liveStartedAt ??
      startTime ??
      (DevMocks.fakeClassSchedule ? DevMocks.classStart : null);

  DateTime? get endsAt =>
      liveEndedAt ??
      endTime ??
      (DevMocks.fakeClassSchedule ? DevMocks.classEnd : null);

  final bool isPublished;
  final ModuleStatus status;
  final bool isAdminCreated;
  final bool isUnlocked;

  /// Whether the student has already acknowledged/claimed this `offer` card.
  /// Null for regular (non-offer) modules.
  final bool? hasResponded;

  /// A promo/info card rather than an actual day of content — shown as a
  /// banner, excluded from "DN" tab numbering.
  bool get isOffer => type == 'offer';

  bool get isLocked => !isUnlocked;

  bool get hasRecording =>
      recordedClassUrl != null && recordedClassUrl!.trim().isNotEmpty;

  /// The live link to open, or null when there's nothing to open.
  ///
  /// While [DevMocks.fakeJoinClassUrl] is on (debug builds only) a class with
  /// no published link borrows the placeholder one, so the join flow can be
  /// exercised before the backend starts sending them. Open the class through
  /// this, never [joinClassUrl] — otherwise the button shows but opens nothing.
  String? get liveClassUrl {
    final url = joinClassUrl?.trim();
    if (url != null && url.isNotEmpty) return url;
    return DevMocks.fakeJoinClassUrl ? DevMocks.joinClassUrl : null;
  }

  bool get hasLiveClass => liveClassUrl != null;

  bool get isScheduled => status == ModuleStatus.scheduled;
  bool get isLive => status == ModuleStatus.live;
  bool get isCompleted => status == ModuleStatus.completed;

  /// Whether tapping the module does something right now: watch the recording,
  /// or join the live class (only when unlocked).
  bool get isPlayable =>
      isUnlocked && (hasRecording || (isLive && hasLiveClass));

  /// Folds `GET /courses/:id/modules/:moduleId` into the row this came from in
  /// `GET /courses/:id/modules`.
  ///
  /// The list payload is trimmed — no links, no schedule — so every class needs
  /// its own detail call to know when it runs and where to join. [detail] wins
  /// wherever it has something to say, with two carve-outs:
  ///
  /// * **Access.** The detail response doesn't send `isUnlocked`, and
  ///   `fromJson` defaults a missing one to *unlocked* — taking it from there
  ///   would quietly unlock every locked class the student opened.
  /// * **Anything else it omits** (a `courseId`, an `order`) falls back to the
  ///   list row rather than being blanked out.
  CourseModuleModel mergeDetail(CourseModuleModel detail) => CourseModuleModel(
    id: id,
    title: detail.title.isNotEmpty ? detail.title : title,
    courseId: detail.courseId ?? courseId,
    bundleId: detail.bundleId ?? bundleId,
    description: detail.description ?? description,
    order: detail.order ?? order,
    type: detail.type ?? type,
    offerData: detail.offerData ?? offerData,
    joinClassUrl: detail.joinClassUrl ?? joinClassUrl,
    recordedClassUrl: detail.recordedClassUrl ?? recordedClassUrl,
    startTime: detail.startTime ?? startTime,
    endTime: detail.endTime ?? endTime,
    liveStartedAt: detail.liveStartedAt ?? liveStartedAt,
    liveEndedAt: detail.liveEndedAt ?? liveEndedAt,
    isPublished: detail.isPublished,
    status: detail.status == ModuleStatus.unknown ? status : detail.status,
    isAdminCreated: detail.isAdminCreated,
    isUnlocked: isUnlocked,
    hasResponded: detail.hasResponded ?? hasResponded,
  );

  CourseModuleModel copyWith({bool? isUnlocked, bool? hasResponded}) {
    return CourseModuleModel(
      id: id,
      title: title,
      courseId: courseId,
      bundleId: bundleId,
      description: description,
      order: order,
      type: type,
      offerData: offerData,
      joinClassUrl: joinClassUrl,
      recordedClassUrl: recordedClassUrl,
      startTime: startTime,
      endTime: endTime,
      liveStartedAt: liveStartedAt,
      liveEndedAt: liveEndedAt,
      isPublished: isPublished,
      status: status,
      isAdminCreated: isAdminCreated,
      isUnlocked: isUnlocked ?? this.isUnlocked,
      hasResponded: hasResponded ?? this.hasResponded,
    );
  }

  factory CourseModuleModel.fromJson(Map<String, dynamic> json) {
    final offerJson = json['offerData'] as Map<String, dynamic>?;
    return CourseModuleModel(
      id: json['id'] as int? ?? 0,
      courseId: json['courseId'] as int?,
      bundleId: json['bundleId'] as int?,
      title: json['title'] as String? ?? '',
      description: json['description'] as String?,
      order: json['order'] as int?,
      type: json['type'] as String?,
      offerData: offerJson == null ? null : ModuleOfferData.fromJson(offerJson),
      joinClassUrl: json['joinClassUrl'] as String?,
      recordedClassUrl: json['recordedClassUrl'] as String?,
      startTime: DateTime.tryParse(json['startTime'] as String? ?? ''),
      endTime: DateTime.tryParse(json['endTime'] as String? ?? ''),
      liveStartedAt: DateTime.tryParse(json['liveStartedAt'] as String? ?? ''),
      liveEndedAt: DateTime.tryParse(json['liveEndedAt'] as String? ?? ''),
      isPublished: json['isPublished'] as bool? ?? true,
      status: ModuleStatus.fromJson(json['status'] as String?),
      isAdminCreated: json['isAdminCreated'] as bool? ?? false,
      isUnlocked: json['isUnlocked'] as bool? ?? true,
      hasResponded: json['hasResponded'] as bool?,
    );
  }
}
