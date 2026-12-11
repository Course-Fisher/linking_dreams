/// Where an advertisement is meant to appear.
///
/// The API types `screen` as a free-form string and only one value has ever
/// been seen in the wild (`"home"`), so this is deliberately open: anything
/// unrecognised lands on [unknown] and simply isn't placed, rather than
/// breaking the parse or being shown in the wrong place.
enum AdScreen { home, courseDetail, checkout, search, any, unknown }

extension AdScreenQuery on AdScreen {
  /// The token sent as `?screen=` when asking the server for one screen's ads.
  ///
  /// The inverse of [_screenFrom], and necessarily a *guess* at the spelling:
  /// the server matches this literally, while the admin panel writes the value
  /// free-form. A miss costs nothing — the filtered response just comes back
  /// short and the unfiltered inventory, matched through the tolerant
  /// normaliser, still carries the ad.
  String? get queryToken => switch (this) {
    AdScreen.home => 'home',
    AdScreen.courseDetail => 'course-detail',
    AdScreen.checkout => 'checkout',
    AdScreen.search => 'search',
    AdScreen.any || AdScreen.unknown => null,
  };
}

/// Where on that screen it sits. Also free-form server-side; only `"top"` has
/// been seen.
enum AdPlacement { top, inline, bottom, course, unknown }

/// What kind of unit it is. Only `"banner"` has been seen. Everything renders
/// as an image unit today — [unknown] is a forward-compatibility hatch, not a
/// reason to hide the ad.
enum AdType { banner, popup, inline, announcement, video, unknown }

/// Strips the spelling differences an admin panel can produce, so
/// `course_detail`, `courseDetail`, `Course-Detail` and `COURSE DETAIL` all
/// compare equal.
String _normalise(String? raw) =>
    (raw ?? '').toLowerCase().replaceAll(RegExp(r'[\s_\-]'), '');

AdScreen _screenFrom(String? raw) => switch (_normalise(raw)) {
  // "Any screen" is saved as `screen: null`.
  '' || 'any' || 'all' => AdScreen.any,
  'home' || 'homescreen' || 'dashboard' => AdScreen.home,
  'checkout' || 'payment' => AdScreen.checkout,
  'search' => AdScreen.search,
  'coursedetail' ||
  'course' ||
  'coursedetails' ||
  'coursepage' => AdScreen.courseDetail,
  _ => AdScreen.unknown,
};

AdPlacement _placementFrom(String? raw) => switch (_normalise(raw)) {
  'top' || 'header' || 'hero' => AdPlacement.top,
  // `center` is the dashboard's word for the mid-page slot.
  'center' ||
  'centre' ||
  'inline' ||
  'middle' ||
  'mid' ||
  'body' => AdPlacement.inline,
  'course' => AdPlacement.course,
  'bottom' || 'footer' => AdPlacement.bottom,
  _ => AdPlacement.unknown,
};

AdType _typeFrom(String? raw) => switch (_normalise(raw)) {
  'banner' => AdType.banner,
  'inline' || 'card' => AdType.inline,
  'announcement' || 'notice' => AdType.announcement,
  'video' => AdType.video,
  'popup' || 'interstitial' || 'modal' => AdType.popup,
  _ => AdType.unknown,
};

/// A promotional unit from `GET /advertisements` (and `/advertisements/:id`,
/// which returns the identical object — there is no richer detail payload).
///
/// Every field beyond `id` is treated as optional. The endpoint is public, so
/// these render for guests too.
class AdvertisementModel {
  const AdvertisementModel({
    required this.id,
    required this.title,
    required this.screen,
    required this.placement,
    required this.type,
    this.rawScreen,
    this.rawPlacement,
    this.rawType,
    this.courseId,
    this.imageUrl,
    this.linkUrl,
    this.metadata,
    this.startsAt,
    this.endsAt,
    this.frequency = AdFrequency.everyOpen,
    this.closeDelaySeconds = 0,
  });

  final int id;
  final String title;

  final AdScreen screen;
  final AdPlacement placement;
  final AdType type;

  /// The server's original spellings, kept for ordering ties and for showing
  /// something truthful when the value didn't map to a known enum.
  final String? rawScreen;
  final String? rawPlacement;
  final String? rawType;

  /// Set when the ad promotes a course in this app — null for a global ad or
  /// one pointing somewhere off-app.
  final int? courseId;

  final String? imageUrl;
  final String? linkUrl;

  /// Free-form JSON. Null on every ad today; the shape is the admin panel's
  /// business, so it's read defensively through [metaString] and never
  /// required.
  final Map<String, dynamic>? metadata;

  /// When the ad runs. The list endpoint only returns running ads; these let
  /// a cached copy stop showing on time.
  final DateTime? startsAt;
  final DateTime? endsAt;

  /// Popups only: how often the same phone may see it.
  final AdFrequency frequency;

  /// Popups only: seconds before the close button appears (0–60).
  final int closeDelaySeconds;

  /// Whether the ad is inside its run window at [now].
  bool isRunningAt(DateTime now) =>
      (startsAt == null || !startsAt!.isAfter(now)) &&
      (endsAt == null || endsAt!.isAfter(now));

  /// An ad with nothing to show is worse than no ad — a titleless, imageless
  /// entry renders as an empty grey box. Callers filter on this.
  bool get isRenderable =>
      // A missing or unparseable id collapses to 0, and every such ad would
      // link to the same guaranteed 404.
      id > 0 &&
      ((imageUrl?.trim().isNotEmpty ?? false) || title.trim().isNotEmpty);

  bool get hasImage => imageUrl?.trim().isNotEmpty ?? false;

  /// Whether tapping through leads anywhere beyond the ad's own detail page.
  bool get hasDestination =>
      courseId != null || (linkUrl?.trim().isNotEmpty ?? false);

  /// A longer line for the detail screen, if the admin put one in `metadata`.
  /// The endpoint itself carries no description field.
  String? get description =>
      metaString(const ['description', 'body', 'subtitle', 'caption']);

  /// The CTA wording, if overridden in `metadata`.
  String? get ctaLabel => metaString(const ['ctaLabel', 'cta', 'buttonText']);

  /// First of [keys] present in [metadata] as a non-blank string.
  String? metaString(List<String> keys) {
    final meta = metadata;
    if (meta == null) return null;
    for (final key in keys) {
      final value = meta[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  /// Whether this ad belongs on [screen] for [courseId].
  ///
  /// `courseId` means two different things depending on where the ad runs, and
  /// conflating them hides ads. On **course detail** it is a filter: a null
  /// one is global and shows on every course, a set one shows only on its own.
  /// Anywhere else it is merely the ad's *destination* — the thing
  /// `_Destination` turns into a "View course" button — and must not gate
  /// whether the ad appears. A home ad promoting course 12 previously matched
  /// nothing at all: `12 == null` on Home, and the wrong screen on course 12.
  ///
  /// The course-detail match has to happen client-side: the API's `courseId`
  /// filter is an exact match, so asking the server for `?courseId=42`
  /// silently drops every global ad.
  bool targets(AdScreen screen, {int? courseId}) {
    // `placement: "course"` means one course's detail page and nowhere else.
    if (placement == AdPlacement.course) {
      return screen == AdScreen.courseDetail &&
          this.courseId != null &&
          this.courseId == courseId;
    }
    // "Any screen" ads show wherever ads are drawn.
    if (this.screen != AdScreen.any && this.screen != screen) return false;
    if (screen != AdScreen.courseDetail) return true;
    if (this.courseId == null) return true;
    return this.courseId == courseId;
  }

  /// Never throws. Every field is read through a helper that returns null on
  /// the wrong type rather than casting — a single `"screen": 1` used to throw
  /// mid-parse, and because the parser runs inside `ApiClient`'s try/catch,
  /// one malformed row turned the **entire** inventory into a failure.
  factory AdvertisementModel.fromJson(Map<String, dynamic> json) {
    final rawScreen = _stringOrNull(json['screen']);
    final rawPlacement = _stringOrNull(json['placement']);
    final rawType = _stringOrNull(json['type']);

    return AdvertisementModel(
      id: _intOrNull(json['id']) ?? 0,
      title: _stringOrNull(json['title'])?.trim() ?? '',
      // Absent/null is "any screen"; a value that isn't a string is junk.
      screen: json['screen'] != null && rawScreen == null
          ? AdScreen.unknown
          : _screenFrom(rawScreen),
      placement: _placementFrom(rawPlacement),
      type: _typeFrom(rawType),
      rawScreen: rawScreen,
      rawPlacement: rawPlacement,
      rawType: rawType,
      courseId: _intOrNull(json['courseId'] ?? json['course_id']),
      // `data:` is allowed for a creative (AdaptiveImage decodes base64) but
      // never for a link.
      imageUrl: _safeUrl(
        json['imageUrl'] ?? json['image'] ?? json['banner'],
        allowData: true,
      ),
      linkUrl: _safeUrl(json['linkUrl'] ?? json['link'] ?? json['url']),
      metadata: _metadataOrNull(json['metadata']),
      startsAt: _dateOrNull(json['startsAt']),
      endsAt: _dateOrNull(json['endsAt']),
      frequency: AdFrequency.fromWire(_stringOrNull(json['frequency'])),
      closeDelaySeconds: (_intOrNull(json['closeDelaySeconds']) ?? 0).clamp(
        0,
        60,
      ),
    );
  }
}

/// How often a popup ad may show on one phone.
enum AdFrequency {
  /// Every time the app is opened (once per app session).
  everyOpen,

  /// At most once per calendar day.
  oncePerDay,

  /// Once, ever.
  once;

  static AdFrequency fromWire(String? raw) => switch (_normalise(raw)) {
    'onceperday' || 'daily' => AdFrequency.oncePerDay,
    'once' => AdFrequency.once,
    _ => AdFrequency.everyOpen,
  };
}

DateTime? _dateOrNull(Object? value) =>
    value is String ? DateTime.tryParse(value.trim()) : null;

String? _stringOrNull(Object? value) => value is String ? value : null;

/// Tolerates `Map<dynamic, dynamic>` (a cached or re-spread body) without
/// throwing on a non-String key — `Map<String, dynamic>.from` does throw on
/// one, which would take the whole inventory down with it.
Map<String, dynamic>? _metadataOrNull(Object? value) {
  if (value is! Map) return null;
  final out = <String, dynamic>{};
  for (final entry in value.entries) {
    final key = entry.key;
    if (key is String) out[key] = entry.value;
  }
  return out.isEmpty ? null : out;
}

/// Ids have arrived as both numbers and numeric strings elsewhere in this API,
/// so neither is assumed here.
int? _intOrNull(Object? value) => switch (value) {
  final int i => i,
  final num n => n.toInt(),
  final String s => int.tryParse(s.trim()),
  _ => null,
};

/// A bare hostname, optionally with a path: `google.com`, `a.example/promo`.
///
/// Requires a dot and an alphabetic last label, so `/uploads/x` (no host) and
/// `1.5` don't qualify.
final RegExp _bareHost = RegExp(r'^[A-Za-z0-9][\w.-]*\.[A-Za-z]{2,}$');

/// A URL this app is willing to act on, or null.
///
/// Ads are third-party content, so the scheme is not taken on trust: only
/// absolute `http`/`https` (plus `data:` for a creative) survive. A
/// `javascript:` or `intent://` payload, a relative `/uploads/x` that
/// `openExternalUrl` would turn into the nonsense `https:///uploads/x`, a
/// blank string — all become null, which the `hasImage` / `hasDestination`
/// guards already handle.
///
/// The one thing that is *repaired* rather than rejected is a scheme-less
/// hostname. The admin panel's link box takes free text and a live ad is
/// published with `"google.com"`; rejecting that left a real promo on screen
/// saying "This promotion has no link." A bare host is unambiguous and is
/// promoted to `https://` — which is strictly safer than the `http` an
/// unqualified domain would otherwise imply.
String? _safeUrl(Object? value, {bool allowData = false}) {
  if (value is! String) return null;
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;

  final uri = Uri.tryParse(trimmed);
  if (uri == null) return null;
  final scheme = uri.scheme.toLowerCase();
  if (allowData && scheme == 'data') return trimmed;
  if (scheme.isEmpty) {
    // Split on the first `/` so `google.com/promo` is judged on its host.
    final host = trimmed.split('/').first;
    return _bareHost.hasMatch(host) ? 'https://$trimmed' : null;
  }
  if (scheme != 'http' && scheme != 'https') return null;
  // `https://` with nothing after it parses fine and goes nowhere.
  return uri.host.isEmpty ? null : trimmed;
}
