import '../../../core/index.dart';

/// How a [CustomerCareContactModel] is reached. A closed set on purpose: the
/// backend can add channels later, and anything this build doesn't know is
/// read as [other] — shown, and opened only when its value is a web link —
/// rather than dropped or guessed at.
enum CustomerCareChannel {
  phone,
  email,
  whatsapp,
  viber,
  messenger,
  telegram,
  other;

  static CustomerCareChannel fromToken(Object? raw) {
    final token = raw?.toString().trim().toLowerCase() ?? '';
    for (final channel in values) {
      if (channel.name == token) return channel;
    }
    if (token.isNotEmpty) {
      AppLogger.i(
        'Unknown customer-care channel "$token" — treated as other',
        name: 'SUPPORT',
      );
    }
    return other;
  }
}

/// One row of `GET /customer-care`: a support contact the admin set up under
/// *Settings → Customer care*. The endpoint returns only active contacts,
/// already in display order, so a list of these is drawn exactly as received.
class CustomerCareContactModel {
  const CustomerCareContactModel({
    required this.id,
    required this.label,
    required this.channel,
    required this.value,
    this.description,
    this.availableHours,
  });

  final int id;

  /// The title to show.
  final String label;

  final CustomerCareChannel channel;

  /// Number, email, handle or URL, exactly as the admin typed it. Free text,
  /// so [launchUri] normalises it rather than trusting its shape.
  final String value;

  final String? description;

  /// Free text ("Sun-Fri, 9:00 AM - 6:00 PM"), shown as is.
  final String? availableHours;

  static String? _text(Object? v) {
    final s = v?.toString().trim();
    return s == null || s.isEmpty ? null : s;
  }

  factory CustomerCareContactModel.fromJson(Map<String, dynamic> json) {
    return CustomerCareContactModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      label: _text(json['label']) ?? '',
      channel: CustomerCareChannel.fromToken(json['channel']),
      value: _text(json['value']) ?? '',
      description: _text(json['description']),
      availableHours: _text(json['availableHours']),
    );
  }

  /// What tapping this contact opens, or null when it is information only
  /// (an `other` value that isn't a web link, or a value with nothing usable
  /// left in it). Follows the link table in the Customer Care API doc.
  Uri? get launchUri {
    final v = value.trim();
    if (v.isEmpty) return null;
    return switch (channel) {
      CustomerCareChannel.phone => _nonEmpty(
        _phoneChars(v),
        (n) => Uri(scheme: 'tel', path: n),
      ),
      CustomerCareChannel.email => Uri(scheme: 'mailto', path: v),
      CustomerCareChannel.whatsapp =>
        _webUri(v) ??
            _nonEmpty(_digits(v), (n) => Uri.parse('https://wa.me/$n')),
      CustomerCareChannel.viber => _nonEmpty(
        _digits(v),
        (n) => Uri.parse('viber://chat?number=%2B$n'),
      ),
      CustomerCareChannel.messenger =>
        _webUri(v) ??
            _nonEmpty(_handle(v), (h) => Uri.parse('https://m.me/$h')),
      CustomerCareChannel.telegram =>
        _webUri(v) ??
            _nonEmpty(_handle(v), (h) => Uri.parse('https://t.me/$h')),
      CustomerCareChannel.other => _webUri(v),
    };
  }

  /// Whether [launchUri] opens a web page (vs. a dialler, mail or chat app).
  bool get opensInBrowser =>
      launchUri?.scheme == 'https' || launchUri?.scheme == 'http';

  static Uri? _nonEmpty(String s, Uri Function(String) build) =>
      s.isEmpty ? null : build(s);

  /// `+977 98-0000 0000` → `+97798000000000`: digits and `+`, for `tel:`.
  static String _phoneChars(String raw) =>
      raw.replaceAll(RegExp(r'[^\d+]'), '');

  /// Digits only, for `wa.me` and Viber (which add their own `+`).
  static String _digits(String raw) => raw.replaceAll(RegExp(r'\D'), '');

  /// `@coursefisher` → `coursefisher`, URL-safe.
  static String _handle(String raw) =>
      Uri.encodeComponent(raw.replaceFirst(RegExp(r'^@+'), '').trim());

  /// [raw] as an `http(s)` link, or null when it isn't one.
  ///
  /// A domain-and-path typed without its scheme (`t.me/coursefisher`,
  /// `www.facebook.com/x`) is promoted to `https://` — the admin box is free
  /// text, and treating that as a handle would build `t.me/t.me/...`. A bare
  /// handle never matches: it has no `.` followed by a `/`.
  static Uri? _webUri(String raw) {
    final v = raw.trim();
    final lower = v.toLowerCase();
    final String candidate;
    if (lower.startsWith('http://') || lower.startsWith('https://')) {
      candidate = v;
    } else if (RegExp(r'^(www\.)?[a-z0-9-]+(\.[a-z0-9-]+)+/').hasMatch(lower)) {
      candidate = 'https://$v';
    } else {
      return null;
    }
    final uri = Uri.tryParse(candidate);
    return uri != null && uri.host.isNotEmpty ? uri : null;
  }
}
