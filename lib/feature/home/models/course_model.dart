import 'package:intl/intl.dart';

import '../../../core/utils/html_text.dart';
import '../../../core/utils/logger.dart';
import 'category_model.dart';
import 'course_section_summary.dart';
import 'instructor_model.dart';
import 'pending_payment_model.dart';
import 'teacher_model.dart';

enum CourseLevel { beginner, intermediate, advanced, unknown }

enum CourseType { online, offline, private, unknown }

/// A marketing badge the admin attached to a course (`labels[]` /
/// `labelOverride` on every course payload) — Udemy's "Bestseller" /
/// "Hot & New" / "Highest rated" row, and the lever the business uses to
/// push a course without touching its price or its position in a rail.
///
/// Deliberately a closed set: the backend writes free-form tokens, so
/// [courseLabelFromToken] normalises and logs anything it doesn't know
/// rather than printing a raw `value_for_money` onto a card.
enum CourseLabel {
  bestSeller,
  hotNew,
  valueForMoney;

  /// The badge text, as a student reads it.
  String get display => switch (this) {
    CourseLabel.bestSeller => 'Bestseller',
    CourseLabel.hotNew => 'Hot & New',
    CourseLabel.valueForMoney => 'Value for money',
  };
}

/// One label token (`"best_seller"`, `"hotNew"`, `"Value For Money"`) as a
/// [CourseLabel]; null for anything unrecognised.
///
/// Punctuation and case are stripped before matching because the vocabulary
/// is written by the admin panel and has already shipped in two spellings
/// (`labels: ["value_for_money"]` next to `isValueForMoney: true`). An
/// unknown token logs — a label the business paid to configure and the app
/// silently drops is exactly the failure that left live `best_seller`
/// courses wearing no badge at all.
CourseLabel? courseLabelFromToken(Object? value) {
  if (value is! String) return null;
  final token = value.toLowerCase().replaceAll(RegExp(r'[\s_\-&]'), '');
  if (token.isEmpty) return null;
  final label = switch (token) {
    'bestseller' || 'bestselling' || 'topseller' => CourseLabel.bestSeller,
    'hotnew' || 'hotandnew' || 'new' => CourseLabel.hotNew,
    'valueformoney' || 'value' => CourseLabel.valueForMoney,
    _ => null,
  };
  if (label == null) {
    AppLogger.e(
      'Unknown course label "$value" — no badge drawn. Add it to CourseLabel.',
      name: 'COURSE',
    );
  }
  return label;
}

/// The signed-in caller's relationship to this course, straight from the
/// preview endpoint's `myEnrollmentStatus`.
///
/// * [active] — purchased/enrolled, content and the "Explore" extras unlock.
/// * [completed] — enrolled and finished. Still an owner: everything [active]
///   unlocks stays unlocked, reviewing included (`docs/student_api.md` §6 —
///   "access is granted while the enrollment status is `active` **or**
///   `completed`"). Leaving it out of this enum was how a finished student got
///   shown "Enroll for free" and then the server's "Already enrolled in this
///   course".
/// * [paymentPending] — an order exists but the gateway hasn't confirmed yet;
///   don't unlock, and surface a "payment processing" CTA instead of "Enroll".
/// * [pendingVerification] — a manual/QR payment proof was submitted and is
///   awaiting admin review; don't unlock, and surface a distinct "under
///   review" CTA (there's no gateway to poll — only an admin can resolve it).
/// * [refunded] / [cancelled] — there was an enrollment and it ended. Not
///   enrolled: the purchase options, free trial included, are offered again
///   and `POST /enrollments/intent` accepts them. Kept apart from [none] so
///   the screen can trust the server over a stale local enrollment row.
/// * [none] — not bought (also what guests get, since the field comes back
///   null), and the catch-all for a word this build doesn't know.
enum MyEnrollmentStatus {
  active,
  completed,
  paymentPending,
  pendingVerification,
  refunded,
  cancelled,
  none;

  /// The enrollment existed and was refunded or cancelled — treat as not
  /// enrolled.
  bool get isEnded =>
      this == MyEnrollmentStatus.refunded ||
      this == MyEnrollmentStatus.cancelled;

  bool get isActive => this == MyEnrollmentStatus.active;
  bool get isCompleted => this == MyEnrollmentStatus.completed;
  bool get isPaymentPending => this == MyEnrollmentStatus.paymentPending;
  bool get isPendingVerification =>
      this == MyEnrollmentStatus.pendingVerification;

  /// Enrolled, whether still in progress or finished — mirrors the enrollment
  /// history, where access is granted while `active`/`completed`. This, not
  /// [isActive], is the question the CTA and the "Explore" extras are asking.
  bool get isEnrolled => isActive || isCompleted;
}

MyEnrollmentStatus _enrollmentStatusFromJson(Object? value) {
  // Not `value as String?`: a backend that one day nests this (or sends the
  // enrollment object itself) would throw a cast error mid-parse and fail the
  // whole course, rather than degrading to "unknown".
  final raw = value is String ? value : null;
  final status = switch (raw) {
    'active' => MyEnrollmentStatus.active,
    'completed' => MyEnrollmentStatus.completed,
    'payment_pending' || 'paymentPending' => MyEnrollmentStatus.paymentPending,
    'pending_verification' ||
    'pendingVerification' => MyEnrollmentStatus.pendingVerification,
    // `cancelled` / `refunded` genuinely mean "no access" — expected, quiet.
    'cancelled' => MyEnrollmentStatus.cancelled,
    'refunded' => MyEnrollmentStatus.refunded,
    null => MyEnrollmentStatus.none,
    _ => MyEnrollmentStatus.none,
  };
  // An unrecognised value lands on "never enrolled", which is the one wrong
  // answer that looks normal on screen. Say so, so the next vocabulary change
  // shows up in the log instead of as a mystery "Already enrolled" 409.
  if (status == MyEnrollmentStatus.none && raw != null) {
    AppLogger.e(
      'Unknown myEnrollmentStatus "$raw" — treating as not enrolled',
      name: 'COURSE',
    );
  }
  return status;
}

CourseLevel _levelFromJson(String? value) => switch (value) {
  'beginner' => CourseLevel.beginner,
  'intermediate' => CourseLevel.intermediate,
  'advanced' => CourseLevel.advanced,
  _ => CourseLevel.unknown,
};

CourseType _typeFromJson(String? value) => switch (value) {
  'online' => CourseType.online,
  'offline' => CourseType.offline,
  'private' => CourseType.private,
  _ => CourseType.unknown,
};

/// `freeTrial` on a course: whether it can be started without paying, how
/// many classes the trial opens, and whether this student holds it now.
class CourseFreeTrial {
  const CourseFreeTrial({
    required this.available,
    this.classCount,
    this.used = false,
  });

  final bool available;
  final int? classCount;

  /// True while the student holds the trial classes. Back to false after a
  /// refund that leaves no paid purchase, when the trial can be taken again.
  final bool used;

  static CourseFreeTrial? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    return CourseFreeTrial(
      available: json['available'] as bool? ?? false,
      classCount: (json['classCount'] as num?)?.toInt(),
      used: json['used'] as bool? ?? false,
    );
  }
}

/// `courseIncludes` as a flat list of lines. Tolerates plain strings and
/// `{ label | title | text }` objects, and drops blanks.
List<String>? _includesFromJson(Object? json) {
  if (json is! List) return null;
  final lines = <String>[];
  for (final item in json) {
    final text = switch (item) {
      final String s => s,
      final Map<dynamic, dynamic> m =>
        (m['label'] ?? m['title'] ?? m['text'] ?? m['name'])?.toString(),
      _ => null,
    };
    final trimmed = text?.trim();
    if (trimmed != null && trimmed.isNotEmpty) lines.add(trimmed);
  }
  return lines;
}

/// A course as returned by `GET /courses`, `/courses/recommended` and
/// `/courses/:id` (list/recommended shape — `sections` is detail-only).
class CourseModel {
  const CourseModel({
    required this.id,
    required this.slug,
    required this.title,
    required this.description,
    required this.isFree,
    required this.level,
    required this.type,
    required this.isFeatured,
    this.enrollmentOpen = true,
    this.price,
    this.discountedPrice,
    this.thumbnail,
    this.promotionalVideo,
    this.category,
    this.teacher,
    this.sectionsCount,
    this.avgRating,
    this.sections,
    this.subtitle,
    this.ratingsCount,
    this.studentsCount,
    this.updatedAt,
    this.language,
    this.captions,
    this.discountEndsAt,
    this.whatYouWillLearn,
    this.requirements,
    this.lecturesCount,
    this.totalDurationMinutes,
    this.articlesCount,
    this.resourcesCount,
    this.hasCertificate,
    this.instructors,
    this.ratingDistribution,
    this.relatedCourses,
    this.myEnrollmentStatus = MyEnrollmentStatus.none,
    this.enrolledCount,
    this.reviewsCount,
    this.startHour,
    this.endHour,
    this.startDate,
    this.endDate,
    this.durationValue,
    this.durationUnit,
    this.effectivePriceRaw,
    this.originalPriceRaw,
    this.hasDiscountRaw,
    this.freeTrial,
    this.pendingPayment,
    this.promotionalVideoKind,
    this.shareUrl,
    this.courseIncludes,
    this.labels,
    this.labelOverride,
    this.isValueForMoney,
    this.totalSeats,
    this.seatsLeft,
    this.isHiddenFromApp = false,
  });

  final int id;
  final String slug;
  final String title;
  final String description;
  final bool isFree;
  final CourseLevel level;
  final CourseType type;
  final bool isFeatured;

  /// Whether the course still takes new students. The backend closes
  /// enrollment once the cohort has started, so a `false` here means "too
  /// late", not "sold out".
  ///
  /// Defaults to **true when the key is absent**, deliberately: every live
  /// payload sends it (`/courses`, `/courses/:id/preview`), but a payload that
  /// forgot to should leave the course buyable and let the intent call refuse
  /// it — locking students out of a course that is actually selling is the
  /// worse failure.
  final bool enrollmentOpen;

  /// Decimal string, or null for free courses.
  final String? price;

  /// Decimal string, or null when there's no active discount.
  final String? discountedPrice;
  final String? thumbnail;
  final String? promotionalVideo;
  final CategoryModel? category;
  final TeacherModel? teacher;
  final int? sectionsCount;
  final double? avgRating;

  /// Populated only on `GET /courses/:id` — the course's published sections.
  final List<CourseSectionSummary>? sections;

  // ── Course-detail fields (mostly `GET /courses/:id`, all nullable) ──────────
  // Every field below is optional so the UI degrades gracefully — a section is
  // hidden entirely when its data is missing. See the backend gap notes in the
  // course-detail screen / CLAUDE.md.

  /// Short one-line headline shown under the title (distinct from the long
  /// [description]), e.g. "Hands-on guide to modern AI…".
  final String? subtitle;

  /// Number of ratings and enrolled students, shown next to the rating.
  final int? ratingsCount;
  final int? studentsCount;

  /// When the course content was last updated ("Last updated 12/2025").
  final DateTime? updatedAt;

  /// Primary teaching language and the available caption/subtitle languages.
  final String? language;
  final List<String>? captions;

  /// When the current discount price expires — drives the "x left at this
  /// price" urgency line.
  final DateTime? discountEndsAt;

  /// "What you'll learn" outcomes and "Requirements" prerequisites.
  final List<String>? whatYouWillLearn;
  final List<String>? requirements;

  /// Curriculum totals for the header ("N lectures • Hh Mm total length").
  final int? lecturesCount;
  final int? totalDurationMinutes;

  /// "This course includes" counts / flags.
  final int? articlesCount;
  final int? resourcesCount;
  final bool? hasCertificate;

  /// Full instructor profiles (the screenshots show one or more). Falls back to
  /// [teacher] when the backend only sends the lightweight single teacher.
  final List<InstructorModel>? instructors;

  /// Star → percentage breakdown for the "Student feedback" bars, e.g.
  /// `{5: 57, 4: 33, 3: 7, 2: 1, 1: 2}`.
  final Map<int, double>? ratingDistribution;

  /// "Students also bought" related courses. Served by its own endpoint
  /// (`GET /courses/:id/related`) — the detail payload no longer embeds them,
  /// so `CourseDetailCubit` fetches and folds them in.
  final List<CourseModel>? relatedCourses;

  /// The caller's enrollment state for this course (`myEnrollmentStatus`).
  /// Guests and non-buyers get [MyEnrollmentStatus.none].
  final MyEnrollmentStatus myEnrollmentStatus;

  /// How many students are enrolled, and how many left a review.
  final int? enrolledCount;
  final int? reviewsCount;

  /// The cohort's recurring daily class window, normalised to 24-hour `HH:mm`.
  /// These are a timetable ("class runs 6:00–8:00 every day"), not a date —
  /// the same pair the backend fires class reminders off. Null for
  /// self-paced courses that have no fixed hour.
  final String? startHour;
  final String? endHour;

  /// The cohort's calendar span — the day the course opens and the day it
  /// wraps. Distinct from [startHour]/[endHour], which are the daily class
  /// window that repeats inside this span.
  final DateTime? startDate;
  final DateTime? endDate;

  /// An explicit course length, sent as a number plus its unit (`8` +
  /// `"weeks"`). Takes precedence over the [startDate]/[endDate] span, since
  /// it's what the instructor actually advertised.
  final int? durationValue;
  final String? durationUnit;

  /// The server's own pricing verdict (`effectivePrice`, `originalPrice`,
  /// `hasDiscount`) — what the student actually pays, already accounting for
  /// any running discount. Read them through [displayPrice], [originalPrice]
  /// and [hasDiscount], which fall back to [price]/[discountedPrice] on a
  /// payload that predates these fields.
  final String? effectivePriceRaw;
  final String? originalPriceRaw;
  final bool? hasDiscountRaw;

  /// Whether the course can be started for free, and how many classes that
  /// covers. Null on a payload that doesn't say.
  final CourseFreeTrial? freeTrial;

  /// The caller's open manual payment for this course, or null when there is
  /// none.
  final PendingPaymentModel? pendingPayment;

  /// What [promotionalVideo] points at: `youtube`, `vimeo` or `file`. Null
  /// when the backend didn't classify it — fall back to sniffing the URL.
  final String? promotionalVideoKind;

  /// The public link to this course, for the share sheet.
  final String? shareUrl;

  /// "This course includes" bullet points, as the admin wrote them.
  final List<String>? courseIncludes;

  /// The marketing badges the admin attached (`labels[]`), in the order the
  /// backend listed them.
  ///
  /// **Null means the payload never mentioned labels**, which is what keeps
  /// the pre-label `isFeatured` fallback in [displayLabels] alive; an empty
  /// list means the admin deliberately labelled nothing. Collapsing the two
  /// would either resurrect the wrong "Bestseller" badge on every featured
  /// course or blank the badge on payloads that predate the field.
  final List<CourseLabel>? labels;

  /// The one label the admin pinned (`labelOverride`). Wins over everything
  /// in [labels] — that is what makes it an override.
  final CourseLabel? labelOverride;

  /// The backend's standalone `isValueForMoney` flag, which ships alongside
  /// (and duplicates) the `value_for_money` token. Read through
  /// [displayLabels]; it only ever *adds* a label.
  final bool? isValueForMoney;

  /// The cohort's capacity, or **null for no limit** — which is most of the
  /// live catalogue. Null must never read as zero: that would mark every
  /// uncapped course sold out and empty the app.
  final int? totalSeats;

  /// Seats still available (`totalSeats - enrolledCount`, as the backend
  /// computes it). Null when the course has no limit, or on a payload that
  /// doesn't say.
  final int? seatsLeft;

  /// The admin's manual "pull this course from the app" switch
  /// (`isHiddenFromApp` on `GET /courses/:id/preview`).
  ///
  /// Defaults to **false when the key is absent**, for the same reason
  /// [enrollmentOpen] defaults to true: the list endpoints don't send it yet,
  /// and a payload that doesn't mention it must leave the course visible.
  /// Defaulting the other way would hide the entire catalogue the moment the
  /// field were renamed — the worst possible failure for a shop.
  final bool isHiddenFromApp;

  /// Whether the cohort has a capacity at all. A `totalSeats` of 0 or less is
  /// read as "unset" rather than "sold out", because that is what an empty
  /// admin field serialises to.
  bool get hasSeatLimit => (totalSeats ?? 0) > 0;

  /// Seats still open, from the backend's own [seatsLeft] where it sent one
  /// and otherwise derived. Null when the course is uncapped.
  int? get seatsRemaining {
    if (!hasSeatLimit) return null;
    final left = seatsLeft;
    if (left != null) return left < 0 ? 0 : left;
    final taken = enrolledCount;
    if (taken == null) return null;
    final remaining = totalSeats! - taken;
    return remaining < 0 ? 0 : remaining;
  }

  /// Every seat is taken.
  ///
  /// False for an uncapped course and for one whose payload didn't carry
  /// enough to tell — "I don't know" is not "sold out", and the server is the
  /// one that can actually refuse an enrollment.
  bool get isSoldOut => (seatsRemaining ?? 1) <= 0;

  /// Whether the app may put this course in front of a browsing student:
  /// the admin hasn't pulled it, and there is a seat to sell.
  ///
  /// Discovery surfaces (showcase rails, search, "Students also bought", an
  /// instructor's courses) filter on this. Content a student already owns
  /// never does — selling out doesn't take the course away from the people
  /// already in it.
  bool get isBrowsable => !isHiddenFromApp && !isSoldOut;

  /// Scarcity line for the course page — "6 of 12 seats left", "Last seat",
  /// "Sold out". Null when the cohort is uncapped, so the row hides.
  String? get seatsLabel {
    final remaining = seatsRemaining;
    if (remaining == null) return null;
    if (remaining <= 0) return 'Sold out — all $totalSeats seats taken';
    if (remaining == 1) return 'Last seat of $totalSeats';
    return '$remaining of $totalSeats seats left';
  }

  /// Every badge to draw, strongest sales signal first and de-duplicated.
  ///
  /// Precedence: the admin's [labelOverride], then [labels] ranked
  /// Bestseller → Hot & New → Value for money, then the `isValueForMoney`
  /// flag. A payload that carries no label information at all falls back to
  /// [isFeatured] as a Bestseller, which is how this app behaved before the
  /// backend had a label vocabulary.
  List<CourseLabel> get displayLabels {
    final out = <CourseLabel>[];
    void add(CourseLabel? label) {
      if (label != null && !out.contains(label)) out.add(label);
    }

    add(labelOverride);
    for (final label in _rankedLabels) {
      add(label);
    }
    if (isValueForMoney == true) add(CourseLabel.valueForMoney);
    if (out.isEmpty && _hasNoLabelInformation && isFeatured) {
      add(CourseLabel.bestSeller);
    }
    return out;
  }

  /// The single badge a card shows. Cards live in fixed-height rails and grid
  /// cells (see CLAUDE.md §3b), so they get one pill, not a wrapping row —
  /// the full set goes on the course-detail page via [displayLabels].
  CourseLabel? get primaryLabel =>
      displayLabels.isEmpty ? null : displayLabels.first;

  /// [labels] ordered by how hard each one sells, rather than by whatever
  /// order the backend happened to serialise them in.
  Iterable<CourseLabel> get _rankedLabels {
    final sent = labels;
    if (sent == null || sent.isEmpty) return const [];
    return CourseLabel.values.where(sent.contains);
  }

  bool get _hasNoLabelInformation =>
      labels == null && labelOverride == null && isValueForMoney == null;

  /// Whether a free trial is on offer for this course.
  bool get hasFreeTrial => freeTrial?.available ?? false;

  /// [description] with its HTML markup stripped, ready for a plain `Text`.
  /// The API returns rich text (`<p>…</p>`), and the app has no HTML renderer.
  String get descriptionText => stripHtml(description);

  /// The price to show front-and-centre: the discounted price when present,
  /// else the base price.
  double? get displayPrice =>
      double.tryParse(effectivePriceRaw ?? discountedPrice ?? price ?? '');

  double? get originalPrice => double.tryParse(originalPriceRaw ?? price ?? '');

  bool get hasDiscount =>
      hasDiscountRaw ?? (discountedPrice != null && discountedPrice != price);

  /// Discount as a whole-number percentage (e.g. 34 for "34% off"), or null
  /// when there's no discount / not enough price data to compute it.
  int? get discountPercent {
    final original = originalPrice;
    final display = displayPrice;
    if (!hasDiscount || original == null || display == null || original <= 0) {
      return null;
    }
    final pct = ((original - display) / original * 100).round();
    return pct > 0 ? pct : null;
  }

  /// True while a time-limited discount is still running.
  bool get hasActiveSale =>
      discountEndsAt != null && discountEndsAt!.isAfter(DateTime.now());

  /// The class window as students read it — "6:00 AM - 8:00 AM", or just the
  /// start time when the backend only sends one end of it. Null when the
  /// course has no timetable, so callers can hide the row entirely.
  String? get classTimeLabel {
    final start = _formatHour(startHour);
    if (start == null) return _formatHour(endHour);
    final end = _formatHour(endHour);
    return end == null ? start : '$start - $end';
  }

  /// How the course is delivered, as the detail page words it. Null for
  /// [CourseType.unknown] so the row hides instead of printing "Unknown" —
  /// the backend leaves `type` off plenty of courses.
  String? get typeLabel => switch (type) {
    CourseType.online => 'Online course',
    CourseType.offline => 'In-person course',
    CourseType.private => 'Private course',
    CourseType.unknown => null,
  };

  /// The cohort's calendar span — "12 Jan - 9 Mar 2026". Drops the repeated
  /// year when both ends share one, and degrades to "Starts …" / "Ends …"
  /// when the backend only sent one end. Null when it sent neither.
  ///
  /// Distinct from [durationLabel], which says *how long* rather than *when*;
  /// the detail page shows them together.
  String? get dateRangeLabel {
    // Local, matching how the class hour is read out of an ISO timestamp — a
    // UTC `startTime` late in the day is the *next* day for a student in
    // Kathmandu, and the two rows must not disagree about which day that is.
    final start = startDate?.toLocal();
    final end = endDate?.toLocal();
    final full = DateFormat('d MMM yyyy');
    if (start != null && end != null) {
      final from = start.year == end.year
          ? DateFormat('d MMM').format(start)
          : full.format(start);
      return '$from - ${full.format(end)}';
    }
    if (start != null) return 'Starts ${full.format(start)}';
    if (end != null) return 'Ends ${full.format(end)}';
    return null;
  }

  /// How long the course runs, in the words a student would use — "10 days",
  /// "2 weeks", "3 months". Prefers the backend's explicit
  /// [durationValue]/[durationUnit]; falls back to the span between
  /// [startDate] and [endDate]. Null when neither is known, so cards hide the
  /// row instead of guessing.
  String? get durationLabel {
    final value = durationValue;
    final unit = _normalisedDurationUnit;
    if (value != null && value > 0 && unit != null) {
      // Hours count teaching time, not wall-clock: "40 working hours".
      return unit == 'hour'
          ? '$value working ${value == 1 ? 'hour' : 'hours'}'
          : _plural(value, unit);
    }

    final start = startDate;
    final end = endDate;
    if (start == null || end == null) return null;
    final days = end.difference(start).inDays;
    if (days <= 0) return null;
    if (days < 14) return _plural(days, 'day');
    if (days < 60) return _plural((days / 7).round(), 'week');
    if (days < 365) return _plural((days / 30).round(), 'month');
    return _plural((days / 365).round(), 'year');
  }

  /// [durationUnit] reduced to a known singular noun, or null when the backend
  /// sent something this app can't spell ("sessions", a typo) — in which case
  /// [durationLabel] falls through to the date span rather than printing junk.
  String? get _normalisedDurationUnit {
    final raw = durationUnit?.trim().toLowerCase();
    if (raw == null || raw.isEmpty) return null;
    final singular = raw.endsWith('s') ? raw.substring(0, raw.length - 1) : raw;
    return const {'hour', 'day', 'week', 'month', 'year'}.contains(singular)
        ? singular
        : null;
  }

  /// [totalDurationMinutes] formatted as "32h 34m" / "45m", or null if unknown.
  String? get formattedDuration {
    final mins = totalDurationMinutes;
    if (mins == null || mins <= 0) return null;
    final h = mins ~/ 60;
    final m = mins % 60;
    if (h == 0) return '${m}m';
    if (m == 0) return '${h}h';
    return '${h}h ${m}m';
  }

  factory CourseModel.fromJson(Map<String, dynamic> json) {
    return CourseModel(
      id: json['id'] as int? ?? 0,
      slug: json['slug'] as String? ?? '',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      isFree: json['isFree'] as bool? ?? false,
      level: _levelFromJson(json['level'] as String?),
      type: _typeFromJson(json['type'] as String?),
      isFeatured: json['isFeatured'] as bool? ?? false,
      enrollmentOpen:
          json['enrollmentOpen'] as bool? ??
          json['enrollment_open'] as bool? ??
          json['isEnrollmentOpen'] as bool? ??
          true,
      price: json['price'] as String?,
      discountedPrice: json['discountedPrice'] as String?,
      thumbnail: json['thumbnail'] as String?,
      promotionalVideo: _firstNonEmpty(json, const [
        'promotionalVideo',
        'promotional_video',
        'promotionalVideoUrl',
        'promoVideo',
        'previewVideo',
      ]),
      category: json['category'] is Map<String, dynamic>
          ? CategoryModel.fromJson(json['category'] as Map<String, dynamic>)
          : null,
      teacher: json['teacher'] is Map<String, dynamic>
          ? TeacherModel.fromJson(json['teacher'] as Map<String, dynamic>)
          : null,
      sectionsCount: json['sectionsCount'] as int?,
      avgRating: (json['avgRating'] as num?)?.toDouble(),
      sections: (json['sections'] as List<dynamic>?)
          ?.map((e) => CourseSectionSummary.fromJson(e as Map<String, dynamic>))
          .toList(),
      subtitle: _firstNonEmpty(json, const [
        'subtitle',
        'sub_title',
        'shortDescription',
        'short_description',
        'headline',
        'tagline',
      ]),
      ratingsCount:
          json['ratingsCount'] as int? ??
          json['reviewsCount'] as int? ??
          json['totalRatings'] as int?,
      studentsCount:
          json['studentsCount'] as int? ??
          json['enrollmentsCount'] as int? ??
          json['totalStudents'] as int?,
      updatedAt: _dateFromJson(json['updatedAt'] ?? json['lastUpdated']),
      language: json['language'] as String?,
      captions: _stringListFromJson(json['captions'] ?? json['subtitles']),
      discountEndsAt: _dateFromJson(
        json['discountEndsAt'] ??
            json['saleEndsAt'] ??
            json['discountExpiresAt'],
      ),
      whatYouWillLearn: _stringListFromJson(
        json['whatYouWillLearn'] ??
            json['learningOutcomes'] ??
            json['objectives'],
      ),
      requirements: _stringListFromJson(
        json['requirements'] ?? json['prerequisites'],
      ),
      lecturesCount:
          json['lecturesCount'] as int? ??
          json['lessonsCount'] as int? ??
          json['totalLectures'] as int?,
      totalDurationMinutes:
          json['totalDurationMinutes'] as int? ??
          json['durationMinutes'] as int?,
      articlesCount: json['articlesCount'] as int?,
      resourcesCount:
          json['resourcesCount'] as int? ?? json['supportFilesCount'] as int?,
      hasCertificate:
          json['hasCertificate'] as bool? ?? json['certificate'] as bool?,
      instructors: (json['instructors'] ?? json['teachers']) is List
          ? ((json['instructors'] ?? json['teachers']) as List)
                .whereType<Map<String, dynamic>>()
                .map(InstructorModel.fromJson)
                .toList()
          : null,
      ratingDistribution: _ratingDistributionFromJson(
        json['ratingDistribution'] ?? json['ratingBreakdown'],
      ),
      myEnrollmentStatus: _enrollmentStatusFromJson(json['myEnrollmentStatus']),
      enrolledCount: json['enrolledCount'] as int?,
      reviewsCount: json['reviewsCount'] as int?,
      startHour: _hourFromJson(
        json['startHour'] ?? json['start_hour'] ?? json['startTime'],
      ),
      endHour: _hourFromJson(
        json['endHour'] ?? json['end_hour'] ?? json['endTime'],
      ),
      startDate: _dateFromJson(
        json['startTime'] ?? json['startDate'] ?? json['start_date'],
      ),
      endDate: _dateFromJson(
        json['endTime'] ?? json['endDate'] ?? json['end_date'],
      ),
      durationValue: _intFromJson(
        json['durationValue'] ?? json['duration_value'] ?? json['duration'],
      ),
      durationUnit: (json['durationUnit'] ?? json['duration_unit']) as String?,
      effectivePriceRaw: json['effectivePrice']?.toString(),
      originalPriceRaw: json['originalPrice']?.toString(),
      hasDiscountRaw: json['hasDiscount'] as bool?,
      freeTrial: CourseFreeTrial.fromJson(json['freeTrial']),
      pendingPayment: PendingPaymentModel.fromJson(json['pendingPayment']),
      promotionalVideoKind: (json['promotionalVideoKind'] as String?)
          ?.trim()
          .toLowerCase(),
      shareUrl: _firstNonEmpty(json, const ['shareUrl', 'share_url']),
      courseIncludes: _includesFromJson(json['courseIncludes']),
      labels: _labelsFromJson(json['labels']),
      labelOverride: courseLabelFromToken(
        json['labelOverride'] ?? json['label_override'],
      ),
      isValueForMoney:
          json['isValueForMoney'] as bool? ??
          json['is_value_for_money'] as bool?,
      totalSeats: _intFromJson(json['totalSeats'] ?? json['total_seats']),
      seatsLeft: _intFromJson(json['seatsLeft'] ?? json['seats_left']),
      isHiddenFromApp:
          json['isHiddenFromApp'] as bool? ??
          json['is_hidden_from_app'] as bool? ??
          json['hiddenFromApp'] as bool? ??
          false,
      relatedCourses:
          (json['relatedCourses'] ??
                  json['alsoBought'] ??
                  json['studentsAlsoBought'])
              is List
          ? ((json['relatedCourses'] ??
                        json['alsoBought'] ??
                        json['studentsAlsoBought'])
                    as List)
                .whereType<Map<String, dynamic>>()
                .map(CourseModel.fromJson)
                .toList()
          : null,
    );
  }
}

/// Filters a list of courses down to what the app may advertise.
///
/// One place for the rule, applied at every **discovery** surface so a
/// sold-out or admin-withdrawn course can't be reached from a rail, a search
/// result, "Students also bought" or an instructor's profile. Deliberately not
/// applied to enrollments or the wishlist — see [CourseModel.isBrowsable].
///
/// This is defence in depth, not the enforcement point: a course the admin
/// pulls has to stop being *served*, or a deep link, a share and a cached list
/// all still reach it. See CLAUDE.md §7e.
extension CourseVisibility on Iterable<CourseModel> {
  List<CourseModel> get browsable =>
      where((course) => course.isBrowsable).toList();

  /// Only the courses the admin hasn't pulled. For surfaces that keep a
  /// sold-out course on screen (the wishlist, where the student chose to save
  /// it) but must still honour a withdrawal.
  List<CourseModel> get notWithdrawn =>
      where((course) => !course.isHiddenFromApp).toList();
}

/// Parses a nullable ISO date string; returns null on missing/invalid input.
/// First of [keys] present as a non-blank string, trimmed; null if none is.
///
/// `??` chaining is wrong here: a backend that sends `"subtitle": ""` next to a
/// populated `shortDescription` would have the empty string win, because `""`
/// is not null. Every alias is checked for actual content instead.
String? _firstNonEmpty(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value is String && value.trim().isNotEmpty) return value.trim();
  }
  return null;
}

/// `labels[]` as [CourseLabel]s. Returns **null when the key is absent** so
/// [CourseModel.displayLabels] can tell "this payload has no opinion" from
/// "the admin labelled nothing"; unknown tokens are dropped (and logged by
/// [courseLabelFromToken]) rather than failing the whole course.
List<CourseLabel>? _labelsFromJson(Object? value) {
  if (value is! List) return null;
  return value.map(courseLabelFromToken).whereType<CourseLabel>().toList();
}

DateTime? _dateFromJson(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

/// Reads a count that may arrive as a number or a numeric string; null for
/// anything else (including a `"8 weeks"`-style string, which belongs in
/// `durationUnit` instead).
int? _intFromJson(Object? value) => switch (value) {
  final num n => n.round(),
  final String s => int.tryParse(s.trim()),
  _ => null,
};

/// "1 day" / "10 days" — the unit comes in singular and gets an `s` when the
/// count isn't 1.
String _plural(int count, String unit) =>
    '$count $unit${count == 1 ? '' : 's'}';

/// Normalises a time-of-day to 24-hour `HH:mm`, accepting every shape the
/// backend has sent one in: `"18:00"`, `"18:00:00"`, `"6:00 PM"`, a bare hour
/// (`18` or `"18"`), or a full ISO timestamp. Returns null for anything that
/// isn't a readable time, so a stray value hides the row instead of printing
/// junk on a card.
String? _hourFromJson(Object? value) {
  if (value == null) return null;

  if (value is num) return _clampHour(value.toInt(), 0);

  final raw = value.toString().trim();
  if (raw.isEmpty) return null;

  // Full timestamp — read the wall-clock time out of it.
  if (raw.contains('T')) {
    final date = DateTime.tryParse(raw)?.toLocal();
    if (date != null) return _clampHour(date.hour, date.minute);
  }

  final match = RegExp(
    r'^(\d{1,2})(?::(\d{2}))?(?::\d{2})?(?:\.\d+)?\s*([AaPp])?\.?[Mm]?\.?$',
  ).firstMatch(raw);
  if (match == null) return null;

  var hour = int.parse(match.group(1)!);
  final minute = int.tryParse(match.group(2) ?? '') ?? 0;
  final meridiem = match.group(3)?.toLowerCase();
  if (meridiem == 'p' && hour < 12) hour += 12;
  if (meridiem == 'a' && hour == 12) hour = 0;

  return _clampHour(hour, minute);
}

/// Formats [hour]:[minute] as `HH:mm`, rejecting out-of-range values.
String? _clampHour(int hour, int minute) {
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
  return '${hour.toString().padLeft(2, '0')}:'
      '${minute.toString().padLeft(2, '0')}';
}

/// Turns a normalised `HH:mm` into the 12-hour label students read
/// ("18:30" → "6:30 PM"). Written by hand rather than via `intl` so the models
/// stay dependency-free like the rest of them.
String? _formatHour(String? value) {
  final parts = value?.split(':');
  if (parts == null || parts.length != 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return null;

  final period = hour >= 12 ? 'PM' : 'AM';
  final display = hour % 12 == 0 ? 12 : hour % 12;
  return '$display:${minute.toString().padLeft(2, '0')} $period';
}

/// Parses a bullet list into a clean `List<String>`, accepting either shape the
/// backend uses: a JSON array, or an HTML string (`<ul><li>…</li></ul>`, which
/// is what the course-preview endpoint returns for `whatYouWillLearn` and
/// `requirements`). Returns null when there's nothing usable.
List<String>? _stringListFromJson(Object? value) {
  final List<String> raw;
  if (value is List) {
    raw = value.map((e) => e?.toString() ?? '').toList();
  } else if (value is String) {
    // Prefer real <li> items; otherwise fall back to newline-separated text.
    raw = htmlListItems(value) ?? stripHtml(value).split('\n');
  } else {
    return null;
  }
  final seen = <String>{};
  final items = raw
      .expand(_splitListItem)
      .map(_cleanListItem)
      .where((e) => e.isNotEmpty && seen.add(e.toLowerCase()))
      .toList();
  return items.isEmpty ? null : items;
}

/// Glyphs authors paste in as bullets, stripped from the start of an item.
/// (`-` and `=` are added to the class separately: inside `[...]` a bare `-`
/// would read as a range.)
const _bulletGlyphs = '•●○◦·▪▫■□►▶▸➤➢→⇒✓✔✅☑✗✘★☆❖◆◇♦–—*+~>';

final _leadingMarker = RegExp(
  '^(?:'
  // Glyph bullets, e.g. "• ", "- ", "✔", "->".
  '[${RegExp.escape(_bulletGlyphs)}=\\-]+\\s*'
  // Checkboxes, e.g. "[ ] ", "[x] ".
  r'|\[[ xX✓]?\]\s*'
  // Numbers, e.g. "1. ", "2) ", "(3) ", "4 - ". A space is required after the
  // marker so "3D modelling" and "2024 trends" survive.
  r'|\(?\d{1,3}\s*[.):\-]\s+'
  // Letters and roman numerals, e.g. "a) ", "B. ", "iv) ".
  r'|\(?(?:[a-zA-Z]|[ivxIVX]{1,4})[.)]\s+'
  ')',
);

/// Markdown emphasis wrapping a whole item, e.g. "**Learn X**".
final _wrappingEmphasis = RegExp(r'^(\*{1,2}|_{1,2})(.+)\1$');

final _inlineBullet = RegExp('\\s*[•●○◦▪■►▶▸➤➢✓✔✅☑]\\s*');

/// Splits an item that carries several points on one line or across lines
/// ("• Build apps • Ship them") into one item per point.
Iterable<String> _splitListItem(String item) sync* {
  for (final line in item.split(RegExp(r'[\r\n]+'))) {
    if (_inlineBullet.allMatches(line).length >= 2) {
      yield* line.split(_inlineBullet);
    } else {
      yield line;
    }
  }
}

/// Strips any leading bullets, numbering and markdown emphasis so the UI can
/// draw exactly one marker of its own.
String _cleanListItem(String item) {
  var text = item.replaceAll(RegExp(r'\s+'), ' ').trim();
  // Markers can stack ("1. • Learn", "- **Learn**"), so peel until nothing
  // changes. Emphasis goes first, or its opening `*` would read as a bullet.
  while (true) {
    final emphasis = _wrappingEmphasis.firstMatch(text);
    final next = (emphasis != null ? emphasis.group(2)! : text)
        .replaceFirst(_leadingMarker, '')
        .trim();
    if (next == text) break;
    text = next;
  }
  return text;
}

/// Parses a `{ "5": 57, "4": 33, … }` star→percentage map into `Map<int,double>`.
Map<int, double>? _ratingDistributionFromJson(Object? value) {
  if (value is! Map) return null;
  final out = <int, double>{};
  value.forEach((key, v) {
    final star = int.tryParse(key.toString());
    final pct = v is num ? v.toDouble() : double.tryParse(v.toString());
    if (star != null && pct != null) out[star] = pct;
  });
  return out.isEmpty ? null : out;
}
