import 'course_model.dart';

/// A course instructor with the profile data the course-detail "Instructors"
/// and instructor-profile screens need.
///
/// This is a superset of [TeacherModel] (which only carries id + name and stays
/// embedded in list/card responses). The backend's exact shape isn't finalised,
/// so every field beyond id/name is nullable and parsed defensively from a few
/// likely key names — sections that lack data are hidden in the UI rather than
/// showing blanks.
class InstructorModel {
  const InstructorModel({
    required this.id,
    required this.name,
    this.headline,
    this.avatarUrl,
    this.bio,
    this.rating,
    this.reviewsCount,
    this.studentsCount,
    this.coursesCount,
    this.courses,
    this.location,
    this.yearsOfExperience,
    this.jobTitle,
    this.currentOrganization,
    this.highestQualification,
    this.academics = const [],
    this.experience = const [],
    this.previousCompanies = const [],
    this.teachingLevels = const [],
    this.teachingLanguages = const [],
  });

  final String id;
  final String name;

  /// Short tagline under the name, e.g. "I build devs, not just apps.".
  final String? headline;
  final String? avatarUrl;
  final String? bio;

  /// Instructor-level rating / review / student / course totals shown as stats.
  final double? rating;
  final int? reviewsCount;
  final int? studentsCount;
  final int? coursesCount;

  /// The instructor's own courses ("My courses (N)" on the profile screen),
  /// when the backend embeds them (e.g. `GET /instructors/:id`).
  final List<CourseModel>? courses;

  final String? location;
  final int? yearsOfExperience;
  final String? jobTitle;
  final String? currentOrganization;

  /// Raw code from the API, e.g. `bachelors`. See [qualificationLabel].
  final String? highestQualification;

  final List<AcademicEntry> academics;

  /// Work and teaching history, newest first as the API sends it.
  final List<ExperienceEntry> experience;

  /// Display names of past employers.
  final List<String> previousCompanies;

  /// Display labels, e.g. "Higher secondary".
  final List<String> teachingLevels;
  final List<String> teachingLanguages;

  /// "Mathematics Teacher at X", "Mathematics Teacher" or "X" — whichever
  /// parts the profile has.
  String? get currentRole {
    final role = jobTitle, org = currentOrganization;
    if (role != null && org != null) return '$role at $org';
    return role ?? org;
  }

  /// Uppercase initials for the avatar fallback (e.g. "Hitesh Choudhary" → "HC").
  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '?';
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }

  /// This profile with [other]'s fields laid over it — the base for merging a
  /// `GET /instructors/:id` response onto the partial model a course page
  /// already had.
  ///
  /// That response carries headline, bio, stats and courses, and provably no
  /// `id`, `name` or `image`. So the merge is deliberately asymmetric:
  ///
  ///  * **identity** — id, name, photo — stays with `this`, the seed, and is
  ///    only taken from [other] where the seed has nothing. Replacing the
  ///    model wholesale blanked the instructor's photo and name the instant
  ///    the fetch landed, on a screen reached from a card that had both;
  ///  * **everything else** is the endpoint's to answer, so [other] wins when
  ///    it says anything at all.
  InstructorModel mergedWith(InstructorModel other) {
    String keep(String mine, String theirs) =>
        mine.trim().isNotEmpty ? mine : theirs;
    String? keepOrNull(String? mine, String? theirs) =>
        (mine?.trim().isNotEmpty ?? false) ? mine : theirs;
    String? takeOrNull(String? mine, String? theirs) =>
        (theirs?.trim().isNotEmpty ?? false) ? theirs : mine;

    return InstructorModel(
      id: keep(id, other.id),
      name: keep(name, other.name),
      avatarUrl: keepOrNull(avatarUrl, other.avatarUrl),
      headline: takeOrNull(headline, other.headline),
      bio: takeOrNull(bio, other.bio),
      rating: other.rating ?? rating,
      reviewsCount: other.reviewsCount ?? reviewsCount,
      studentsCount: other.studentsCount ?? studentsCount,
      coursesCount: other.coursesCount ?? coursesCount,
      courses: (other.courses?.isNotEmpty ?? false) ? other.courses : courses,
      location: takeOrNull(location, other.location),
      yearsOfExperience: other.yearsOfExperience ?? yearsOfExperience,
      jobTitle: takeOrNull(jobTitle, other.jobTitle),
      currentOrganization: takeOrNull(
        currentOrganization,
        other.currentOrganization,
      ),
      highestQualification: takeOrNull(
        highestQualification,
        other.highestQualification,
      ),
      academics: other.academics.isNotEmpty ? other.academics : academics,
      experience: other.experience.isNotEmpty ? other.experience : experience,
      previousCompanies: other.previousCompanies.isNotEmpty
          ? other.previousCompanies
          : previousCompanies,
      teachingLevels: other.teachingLevels.isNotEmpty
          ? other.teachingLevels
          : teachingLevels,
      teachingLanguages: other.teachingLanguages.isNotEmpty
          ? other.teachingLanguages
          : teachingLanguages,
    );
  }

  /// True when there's enough data to make a profile screen worth opening
  /// (more than just a bare id + name).
  bool get hasProfile =>
      (headline?.trim().isNotEmpty ?? false) ||
      (bio?.trim().isNotEmpty ?? false) ||
      rating != null ||
      reviewsCount != null ||
      studentsCount != null ||
      coursesCount != null ||
      (courses?.isNotEmpty ?? false) ||
      academics.isNotEmpty ||
      experience.isNotEmpty ||
      teachingLevels.isNotEmpty;

  factory InstructorModel.fromJson(Map<String, dynamic> json) {
    // `courses` may arrive either as a count (int) or an embedded list.
    final coursesRaw = json['courses'] ?? json['myCourses'];
    final allCourses = coursesRaw is List
        ? coursesRaw
              .whereType<Map<String, dynamic>>()
              .map(CourseModel.fromJson)
              .toList()
        : null;
    // "My courses" is a discovery surface, so a sold-out or admin-withdrawn
    // course is not listed...
    final coursesList = allCourses?.browsable;
    // ...but identity is read from the *unfiltered* list. `GET /instructors/:id`
    // identifies nobody — the response has no `id` and no `name`. Each
    // embedded course names its teacher, though, which is the same person, so
    // a deep link to this screen still has something to show. Reading the
    // filtered list instead would blank the name of anyone whose every course
    // happens to be full.
    final teacher = (allCourses == null || allCourses.isEmpty)
        ? null
        : allCourses.first.teacher;

    return InstructorModel(
      id: json['id']?.toString() ?? teacher?.id ?? '',
      name: json['name'] as String? ?? teacher?.name ?? '',
      headline:
          json['headline'] as String? ??
          json['title'] as String? ??
          json['tagline'] as String?,
      // `teacher.image` carries no photo on this endpoint today, but it is
      // the same person and costs nothing to read if it ever does.
      avatarUrl:
          json['image'] as String? ??
          json['avatarUrl'] as String? ??
          json['avatar'] as String? ??
          teacher?.image,
      bio: json['bio'] as String? ?? json['about'] as String?,
      rating:
          (json['rating'] as num?)?.toDouble() ??
          (json['avgRating'] as num?)?.toDouble(),
      reviewsCount: json['reviewsCount'] as int? ?? json['reviews'] as int?,
      studentsCount:
          json['studentsCount'] as int? ??
          json['students'] as int? ??
          json['totalStudents'] as int?,
      coursesCount:
          json['coursesCount'] as int? ??
          (coursesRaw is int ? coursesRaw : coursesList?.length),
      courses: coursesList,
      location: _text(json['location']),
      yearsOfExperience: _int(json['yearsOfExperience']),
      jobTitle: _text(json['jobTitle']),
      currentOrganization: _text(json['currentOrganization']),
      highestQualification: _text(json['highestQualification']),
      academics: _list(json['academics'], AcademicEntry.fromJson),
      // `teaching` is teaching history in the same shape as `experience`;
      // one timeline reads better than two near-identical lists.
      experience: [
        ..._list(json['experience'], ExperienceEntry.fromJson),
        ..._list(json['teaching'], ExperienceEntry.fromJson),
      ],
      previousCompanies: _unique(
        _list(
          json['previousCompanies'],
          (e) => _text(e) ?? (e is Map ? _firstText(e, _orgKeys) : null),
        ),
      ),
      teachingLevels: _unique(
        _list(json['teachingLevels'], (e) => _humanize(_text(e))),
      ),
      teachingLanguages: _unique(
        _list(json['teachingLanguages'], (e) => _humanize(_text(e))),
      ),
    );
  }
}

/// One degree from `academics`.
class AcademicEntry {
  const AcademicEntry({
    this.qualification,
    this.fieldOfStudy,
    this.institution,
    this.graduationYear,
    this.name,
  });

  /// Raw code, e.g. `bachelors`. See [qualificationLabel].
  final String? qualification;
  final String? fieldOfStudy;
  final String? institution;
  final String? graduationYear;

  /// The API's own one-line summary, e.g. "Bachelor's degree — Campus".
  /// Only used when the structured fields are missing.
  final String? name;

  /// The most specific line available: the field of study, else the degree.
  String get title =>
      fieldOfStudy ?? qualificationLabel(qualification) ?? name ?? 'Degree';

  /// Degree and institution, minus whatever [title] already says.
  String? get subtitle {
    final degree = qualificationLabel(qualification);
    final parts = [if (degree != null && degree != title) degree, ?institution];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  static AcademicEntry? fromJson(Object? json) {
    if (json is String) {
      final text = _text(json);
      return text == null ? null : AcademicEntry(name: text);
    }
    if (json is! Map) return null;
    final entry = AcademicEntry(
      qualification: _firstText(json, const [
        'qualification',
        'degree',
        'level',
      ]),
      fieldOfStudy: _firstText(json, const [
        'fieldOfStudy',
        'field',
        'major',
        'subject',
      ]),
      institution: _firstText(json, const [
        'institution',
        'school',
        'college',
        'university',
      ]),
      graduationYear: _firstText(json, const [
        'graduationYear',
        'year',
        'endYear',
        'completedYear',
      ]),
      name: _firstText(json, const ['name', 'title']),
    );
    final empty =
        entry.qualification == null &&
        entry.fieldOfStudy == null &&
        entry.institution == null &&
        entry.name == null;
    return empty ? null : entry;
  }
}

/// One role from `experience` or `teaching`.
class ExperienceEntry {
  const ExperienceEntry({
    this.title,
    this.organization,
    this.start,
    this.end,
    this.isCurrent = false,
    this.description,
  });

  final String? title;
  final String? organization;
  final String? start;
  final String? end;
  final bool isCurrent;
  final String? description;

  /// "2019 – Present", "Jan 2020 – Mar 2022", "Since 2018", or null.
  String? get period {
    final from = _formatDate(start);
    final to = isCurrent ? 'Present' : _formatDate(end);
    if (from != null && to != null) return '$from – $to';
    if (from != null) return 'Since $from';
    return to == 'Present' ? 'Current' : to;
  }

  static ExperienceEntry? fromJson(Object? json) {
    if (json is String) {
      final text = _text(json);
      return text == null ? null : ExperienceEntry(title: text);
    }
    if (json is! Map) return null;
    final current =
        json['isCurrent'] ?? json['current'] ?? json['currentlyWorking'];
    final end = _firstText(json, const ['endDate', 'to', 'end', 'endYear']);
    final entry = ExperienceEntry(
      title: _firstText(json, const [
        'title',
        'role',
        'position',
        'jobTitle',
        'designation',
        'subject',
      ]),
      organization: _firstText(json, _orgKeys),
      start: _firstText(json, const [
        'startDate',
        'from',
        'start',
        'startYear',
      ]),
      end: end,
      isCurrent:
          current == true || (end != null && end.toLowerCase() == 'present'),
      description: _firstText(json, const [
        'description',
        'summary',
        'details',
      ]),
    );
    return entry.title == null && entry.organization == null ? null : entry;
  }
}

/// Human label for a qualification code: `bachelors` → "Bachelor's degree".
String? qualificationLabel(String? code) {
  if (code == null) return null;
  final key = code.toLowerCase().replaceAll(RegExp(r'[\s_\-.]+'), '');
  return switch (key) {
    'see' || 'slc' || 'secondary' => 'SEE / SLC',
    'plustwo' ||
    '+2' ||
    'highersecondary' ||
    'intermediate' => 'Higher secondary (+2)',
    'diploma' => 'Diploma',
    'bachelor' || 'bachelors' || 'undergraduate' => "Bachelor's degree",
    'master' || 'masters' || 'postgraduate' => "Master's degree",
    'mphil' => 'MPhil',
    'phd' || 'doctorate' => 'PhD',
    _ => _humanize(code),
  };
}

const _orgKeys = [
  'company',
  'organization',
  'organisation',
  'institution',
  'school',
  'employer',
  'name',
];

String? _text(Object? value) {
  if (value is num) return '$value';
  if (value is! String) return null;
  final t = value.trim();
  return t.isEmpty ? null : t;
}

String? _firstText(Map<dynamic, dynamic> json, List<String> keys) {
  for (final k in keys) {
    final t = _text(json[k]);
    if (t != null) return t;
  }
  return null;
}

int? _int(Object? value) =>
    value is num ? value.toInt() : int.tryParse('${value ?? ''}');

List<T> _list<T>(Object? value, T? Function(Object?) parse) => value is List
    ? value.map(parse).whereType<T>().toList(growable: false)
    : const [];

/// Drops case-insensitive duplicates, keeping the first spelling.
List<String> _unique(List<String> items) {
  final seen = <String>{};
  return items.where((e) => seen.add(e.toLowerCase())).toList(growable: false);
}

/// `higher_secondary` → "Higher secondary". Leaves already-formatted text
/// ("English", "IOE Pulchowk") alone.
String? _humanize(String? code) {
  if (code == null) return null;
  if (!RegExp(r'^[a-z0-9_\-]+$').hasMatch(code)) return code;
  final words = code.replaceAll(RegExp(r'[_\-]+'), ' ').trim();
  if (words.isEmpty) return null;
  return words[0].toUpperCase() + words.substring(1);
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// ISO dates → "Jan 2020"; years and anything else pass through.
String? _formatDate(String? raw) {
  if (raw == null) return null;
  if (raw.toLowerCase() == 'present') return 'Present';
  final date = DateTime.tryParse(raw);
  if (date == null) return raw;
  return '${_months[date.month - 1]} ${date.year}';
}
