import '../../../core/utils/nepal_time.dart';

/// What a row in the `/modules` feed actually *is*.
///
/// Only [regular] is a day of class. The other four are "slot" cards — an
/// admin-authored panel that rides along in the same ordered feed and renders
/// from [ModuleOfferData] instead of a video and a schedule. The type doesn't
/// change that payload's shape; it changes how the card is dressed and what
/// the student is allowed to do with it (see [acceptsResponse]).
enum ModuleType {
  /// A cohort class — the thing the player is actually for.
  regular,

  /// A promo the student can answer: the only type that accepts a response.
  offer,

  /// A paywall card — the way on costs money.
  payment,

  /// An announcement. Read-only by design.
  notification,

  /// A banner advertising something off this course.
  ad,

  /// A slot type this build doesn't know yet. Treated as a card, not a class:
  /// guessing "class" would mint a bogus day tab and send five content
  /// requests after a module that has none.
  unknown;

  factory ModuleType.fromJson(String? value) =>
      switch (value?.trim().toLowerCase()) {
        null || '' || 'regular' => ModuleType.regular,
        'offer' => ModuleType.offer,
        'payment' => ModuleType.payment,
        'notification' => ModuleType.notification,
        'ad' => ModuleType.ad,
        _ => ModuleType.unknown,
      };

  /// A card in the feed rather than a day of class. Everything that counts,
  /// numbers or loads *classes* filters on this.
  bool get isSlot => this != ModuleType.regular;

  /// Whether `POST /courses/:c/modules/:m/respond` means anything here. Only
  /// offers carry `hasResponded`, and only offers accept a response — the
  /// other slot types are one-way.
  bool get acceptsResponse => this == ModuleType.offer;

  /// The chip label in the day strip. Short: it sits in a row of "D1 / D2".
  String get tabLabel => switch (this) {
    ModuleType.regular => '',
    ModuleType.offer => 'Offer',
    ModuleType.payment => 'Payment',
    ModuleType.notification => 'Notice',
    ModuleType.ad => 'Ad',
    ModuleType.unknown => 'Info',
  };

  /// The small all-caps tag on the card itself.
  String get badgeLabel => switch (this) {
    ModuleType.regular => '',
    ModuleType.offer => 'OFFER',
    ModuleType.payment => 'PAYMENT',
    ModuleType.notification => 'NOTICE',
    ModuleType.ad => 'AD',
    ModuleType.unknown => 'INFO',
  };
}

/// How a slot card is laid out — the one field that really does change what
/// gets rendered. Sent inside `offerData`, not on the module.
enum OfferLayout {
  /// Image + a single call-to-action pointing at [ModuleOfferData.ctaUrl].
  cta,

  /// Image + a set of options the student picks one of.
  choices,

  /// A plain announcement panel: no interactive element of its own.
  info,

  /// Missing or unrecognised. Rendered as [info] — copy with no controls is
  /// the one layout that can't misfire.
  unknown;

  factory OfferLayout.fromJson(String? value) =>
      switch (value?.trim().toLowerCase()) {
        'cta' => OfferLayout.cta,
        'choices' => OfferLayout.choices,
        'info' => OfferLayout.info,
        _ => OfferLayout.unknown,
      };
}

/// One selectable option on a `layout: "choices"` card.
class ModuleOfferChoice {
  const ModuleOfferChoice({
    required this.id,
    required this.label,
    this.description,
    this.couponId,
  });

  /// Client-generated (a uuid), stable across admin edits — this is what goes
  /// back in the response body, not the index.
  final String id;
  final String label;
  final String? description;

  /// Reference only. Nothing server-side applies a discount from this; the
  /// student still types the coupon code at checkout. Kept so a card can name
  /// the code the option corresponds to.
  final int? couponId;

  factory ModuleOfferChoice.fromJson(Map<String, dynamic> json) =>
      ModuleOfferChoice(
        id: json['id']?.toString() ?? '',
        label: json['label'] as String? ?? '',
        description: json['description'] as String?,
        couponId: json['couponId'] as int?,
      );
}

/// The card content shared by every slot type (`offer`, `payment`,
/// `notification`, `ad`) — one JSON shape, four dresses.
///
/// Null when the module has no card content yet, and also whenever the student
/// can't see it: the list endpoint blanks `offerData` on a locked slot module
/// rather than sending content they haven't earned. [CourseModuleModel.title]
/// and `description` stay readable in that case.
class ModuleOfferData {
  const ModuleOfferData({
    this.image,
    this.layout = OfferLayout.unknown,
    this.ctaUrl,
    this.choices = const [],
    this.videoUrl,
  });

  /// A static thumbnail / artwork image URL (Cloudinary, etc.).
  final String? image;

  /// Which of the three layouts to draw.
  final OfferLayout layout;

  /// Where the call-to-action goes. Only honoured on [OfferLayout.cta] — the
  /// backend stores whatever it's sent, including fields the layout doesn't
  /// use, so reading it anywhere else would surface a stray link.
  final String? ctaUrl;

  /// The options on a [OfferLayout.choices] card. Same caveat as [ctaUrl].
  final List<ModuleOfferChoice> choices;

  /// Optional YouTube or Google Drive video URL.
  ///
  /// When present the card hero becomes a tappable video thumbnail (YouTube
  /// IFrame or Drive WebView) instead of a static image.
  final String? videoUrl;

  /// Whether this card has a playable video.
  bool get hasVideo => videoUrl != null && videoUrl!.trim().isNotEmpty;

  /// Whether this card has artwork to lead with.
  bool get hasImage => image != null && image!.trim().isNotEmpty;

  /// The link a [OfferLayout.cta] card opens, or null when there's nothing
  /// usable there — an unset CTA arrives as `""` as often as as `null`.
  String? get ctaLink {
    if (layout != OfferLayout.cta) return null;
    final url = ctaUrl?.trim();
    return (url == null || url.isEmpty) ? null : url;
  }

  /// The link a card of [type] opens on tap of its image or button, or null
  /// when it has none (then the card isn't tappable).
  ///
  /// Ads and notices have nothing else to do, so their `ctaUrl` counts under
  /// any layout — the dashboard fills it on an `info` ad. An offer or a
  /// payment card keeps the [OfferLayout.cta] rule of [ctaLink]: a choices
  /// card can carry a stray URL the layout doesn't use.
  String? linkFor(ModuleType type) {
    if (type != ModuleType.ad && type != ModuleType.notification) {
      return ctaLink;
    }
    final url = ctaUrl?.trim();
    return (url == null || url.isEmpty) ? null : url;
  }

  /// The options to draw, empty unless this really is a choices card.
  List<ModuleOfferChoice> get pickableChoices =>
      layout == OfferLayout.choices ? choices : const [];

  factory ModuleOfferData.fromJson(Map<String, dynamic> json) =>
      ModuleOfferData(
        image: json['image'] as String?,
        layout: OfferLayout.fromJson(json['layout'] as String?),
        ctaUrl: json['ctaUrl'] as String?,
        choices:
            (json['choices'] as List<dynamic>?)
                ?.whereType<Map<String, dynamic>>()
                .map(ModuleOfferChoice.fromJson)
                .toList() ??
            const [],
        videoUrl: json['videoUrl'] as String?,
      );
}

/// Tab labels for a flat `/modules` feed, in API order: slot cards read as
/// their type ("Offer", "Payment", "Notice", "Ad"), everything else is
/// numbered "DN" (compact, so a long cohort's tab strip stays scannable).
///
/// Slot cards keep whatever position the backend gave them (first, middle,
/// last) and are skipped by the numbering, so the day count stays continuous —
/// `[offer, a, b]` → `Offer, D1, D2`; `[a, offer, b]` → `D1, Offer, D2`.
List<String> moduleTabLabels(List<CourseModuleModel> modules) {
  var day = 0;
  return [
    for (final m in modules)
      if (m.isSlot) m.type.tabLabel else 'D${++day}',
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

  /// Which option the student picked on a `layout: "choices"` card — the
  /// choice's own client-generated id. Null for a plain acknowledgement.
  final String? choiceId;
  final DateTime? createdAt;

  factory ModuleOfferResponse.fromJson(Map<String, dynamic> json) =>
      ModuleOfferResponse(
        id: json['id'] as int? ?? 0,
        moduleId: json['moduleId'] as int?,
        courseId: json['courseId'] as int?,
        studentId: json['studentId']?.toString(),
        choiceId: json['choiceId']?.toString(),
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      );
}

/// Lifecycle of a cohort [CourseModuleModel] (a live class).
enum ModuleStatus {
  /// **Today's class**, not yet started; has a
  /// [CourseModuleModel.joinClassUrl]. The backend only moves a class into
  /// `scheduled` on the day it runs — a class further out stays out of this
  /// state — so it's the signal the UI highlights as "Today".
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
    this.type = ModuleType.regular,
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
    this.canJoin,
    this.liveState,
    this.completedNote,
    this.isPhysical = false,
    this.location,
    this.reportingTime,
    this.isCurrent = false,
  });

  final int id;
  final int? courseId;

  /// Legacy grouping key from the older bundled `/modules` response; unused
  /// now that the API returns a flat, already-ordered list.
  final int? bundleId;
  final String title;
  final String? description;
  final int? order;

  /// Class, or one of the four slot cards. Absent means [ModuleType.regular]:
  /// a row with no type is a day of content.
  final ModuleType type;

  /// The card content for a slot module. Null for a class, for a slot card the
  /// admin hasn't filled in, and for a *locked* slot card — the list endpoint
  /// blanks it rather than sending content the student hasn't earned.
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
  /// they exist, the planned ones until then. Null when the API sent neither —
  /// the schedule panel hides rather than inventing a window.
  DateTime? get startsAt => liveStartedAt ?? startTime;

  DateTime? get endsAt => liveEndedAt ?? endTime;

  final bool isPublished;
  final ModuleStatus status;
  final bool isAdminCreated;
  final bool isUnlocked;

  /// Whether the student has already acknowledged/claimed this `offer` card.
  /// Null for regular (non-offer) modules.
  final bool? hasResponded;

  /// The server's verdict on whether the class can be joined right now: true
  /// from the scheduled start until the scheduled end (or earlier, once the
  /// teacher presses Start class); false for cancelled, completed and
  /// physical classes and classes with no link. Null on a payload that
  /// predates the field — see [isJoinable].
  final bool? canJoin;

  /// Where the live class stands (`completed` once it's over). Kept as the raw
  /// string: only `completed` is acted on.
  final String? liveState;

  /// What to say in place of Join once the class is over ("Live class is
  /// already completed").
  final String? completedNote;

  /// A class of a physical course — there is nothing to join online, only a
  /// place and a time to turn up.
  final bool isPhysical;
  final String? location;

  /// Free text ("08:45"), shown as written.
  final String? reportingTime;

  /// The server's pick for the class the student is on: the live one, else
  /// the first not completed or cancelled. At most one class in the feed has
  /// it; none once every class is done. Never set on a slot card.
  final bool isCurrent;

  /// The live session has finished.
  bool get isLiveCompleted =>
      liveState?.trim().toLowerCase() == 'completed' || isCompleted;

  /// The class was called off.
  bool get isCancelled {
    final state = liveState?.trim().toLowerCase();
    return state == 'cancelled' || state == 'canceled';
  }

  /// An online class the student can open that hasn't started (or at least
  /// isn't joinable) yet and isn't over — what the disabled "Join the class"
  /// button stands for. The backend opens `canJoin` at the scheduled start,
  /// so the player re-asks while this holds and the start is near.
  bool get isAwaitingJoin {
    if (isSlot || isLocked || isPhysical || isCancelled) return false;
    if (isLiveCompleted || hasEnded || isJoinable || hasRecording) return false;
    final start = startsAt;
    return start == null ||
        start.difference(DateTime.now()) < const Duration(hours: 2);
  }

  /// Whether Join should be offered. [canJoin] decides whenever the backend
  /// sent it; an older payload falls back to "has a link and isn't over".
  bool get isJoinable =>
      hasLiveClass && (canJoin ?? !isLiveCompleted) && !isPhysical;

  /// The line to show once the class is over.
  String get completedNoteText {
    final note = completedNote?.trim();
    return note == null || note.isEmpty
        ? 'Live class is already completed'
        : note;
  }

  /// A card rather than an actual day of content — shown as a banner,
  /// excluded from "DN" tab numbering, and never auto-opened by the player.
  bool get isSlot => type.isSlot;

  /// The one slot type a student can answer.
  bool get isOffer => type == ModuleType.offer;

  /// A paywall card: the way past this point costs money.
  bool get isPaymentSlot => type == ModuleType.payment;

  /// Whether this card has content to draw at all. False for a locked slot
  /// card, whose `offerData` the server blanks — the title and description
  /// still read, so the card says what it is and why it's shut.
  bool get hasSlotContent => offerData != null;

  bool get isLocked => !isUnlocked;

  bool get hasRecording =>
      recordedClassUrl != null && recordedClassUrl!.trim().isNotEmpty;

  /// The live link to open, or null when there's nothing to open — the API
  /// sends an unpublished link as `""`, which is not something to hand to a
  /// browser. Open the class through this, never [joinClassUrl] directly.
  String? get liveClassUrl {
    final url = joinClassUrl?.trim();
    return (url == null || url.isEmpty) ? null : url;
  }

  bool get hasLiveClass => liveClassUrl != null;

  bool get isScheduled => status == ModuleStatus.scheduled;

  /// Whether this class falls on today's date.
  ///
  /// The date decides whenever the class carries one: the backend flips a
  /// class to `completed` the moment it ends, so by lunchtime today's class no
  /// longer reads as scheduled — but it's still today's class, and the student
  /// still wants to find it. [ModuleStatus.scheduled] is the fallback for a
  /// feed that sends no times at all.
  ///
  /// "Today" is Kathmandu's today — the schedule's own clock (see NepalTime).
  bool get isToday => startsAt?.isTodayInNepal ?? isScheduled;

  /// Whether this class carries a date and that date is today — [isToday]
  /// without the status fallback. What the player opens on: a feed that dates
  /// nothing can mark every upcoming class `scheduled`, and "today" has to
  /// name one class, not all of them.
  bool get isDatedToday => startsAt?.isTodayInNepal ?? false;

  /// Whether the class has already finished. False when it carries no end —
  /// an unfinished class and an untimed one both still lie ahead.
  bool get hasEnded =>
      endsAt != null && endsAt!.toLocal().isBefore(DateTime.now());

  /// Today's class, open to the student and not over yet — the only case the
  /// UI promotes with a filled badge and a pulse. A locked class stays
  /// locked-looking on its own day: blinking "Today" at something they can't
  /// open is a tease, not a nudge. A class that has already run gets the same
  /// treatment for the opposite reason — there's nothing left to hurry to.
  /// The plain [isToday] still holds either way, so the day can be stated
  /// quietly.
  bool get isOpenToday => isToday && isUnlocked && !hasEnded;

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
    // A detail payload that omits `type` parses as `regular`; taking that
    // would turn a slot card into a phantom class, so only a real slot type
    // from the detail response overrides the list row.
    type: detail.type.isSlot ? detail.type : type,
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
    canJoin: detail.canJoin ?? canJoin,
    liveState: detail.liveState ?? liveState,
    completedNote: detail.completedNote ?? completedNote,
    isPhysical: detail.isPhysical || isPhysical,
    location: detail.location ?? location,
    reportingTime: detail.reportingTime ?? reportingTime,
    // List-only, like access: the detail call doesn't know the rest of the
    // feed, so it can't say which class is current.
    isCurrent: isCurrent,
  );

  /// This class (already merged with its detail) brought up to date with a
  /// fresh list [row] — the other direction from [mergeDetail]. The list is
  /// the authority on access, status, schedule and `canJoin`; only what the
  /// list never carries (the join and recording links, a description) is kept
  /// from before. A link is dropped once the row says the class can't be
  /// joined: the server sends none then.
  CourseModuleModel withListFields(CourseModuleModel row) => CourseModuleModel(
    id: id,
    title: row.title.isNotEmpty ? row.title : title,
    courseId: row.courseId ?? courseId,
    bundleId: row.bundleId ?? bundleId,
    description: row.description ?? description,
    order: row.order ?? order,
    type: row.type,
    offerData: row.offerData ?? offerData,
    joinClassUrl: row.joinClassUrl ?? (row.canJoin == false ? null : joinClassUrl),
    recordedClassUrl: row.recordedClassUrl ?? recordedClassUrl,
    startTime: row.startTime ?? startTime,
    endTime: row.endTime ?? endTime,
    liveStartedAt: row.liveStartedAt ?? liveStartedAt,
    liveEndedAt: row.liveEndedAt ?? liveEndedAt,
    isPublished: row.isPublished,
    status: row.status == ModuleStatus.unknown ? status : row.status,
    isAdminCreated: row.isAdminCreated,
    isUnlocked: row.isUnlocked,
    hasResponded: row.hasResponded ?? hasResponded,
    canJoin: row.canJoin ?? canJoin,
    liveState: row.liveState ?? liveState,
    completedNote: row.completedNote ?? completedNote,
    isPhysical: row.isPhysical || isPhysical,
    location: row.location ?? location,
    reportingTime: row.reportingTime ?? reportingTime,
    isCurrent: row.isCurrent,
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
      canJoin: canJoin,
      liveState: liveState,
      completedNote: completedNote,
      isPhysical: isPhysical,
      location: location,
      reportingTime: reportingTime,
      isCurrent: isCurrent,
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
      type: ModuleType.fromJson(json['type'] as String?),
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
      canJoin: json['canJoin'] as bool?,
      liveState: json['liveState'] as String?,
      completedNote: json['completedNote'] as String?,
      isPhysical: json['isPhysical'] as bool? ?? false,
      location: _blankToNull(json['location']),
      reportingTime: _blankToNull(json['reportingTime']),
      isCurrent: json['isCurrent'] as bool? ?? false,
    );
  }
}

/// A trimmed string, or null when the value is absent or blank.
String? _blankToNull(Object? value) {
  final text = value?.toString().trim();
  return text == null || text.isEmpty ? null : text;
}
