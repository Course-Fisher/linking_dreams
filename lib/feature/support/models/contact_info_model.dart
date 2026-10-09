/// `GET /settings/contact` — how to reach the platform. Every field is
/// optional; the screen draws only the channels that are set.
class ContactInfoModel {
  const ContactInfoModel({
    this.phone,
    this.whatsapp,
    this.email,
    this.address,
    this.website,
    this.facebook,
    this.instagram,
    this.supportHours,
  });

  final String? phone;
  final String? whatsapp;
  final String? email;
  final String? address;
  final String? website;
  final String? facebook;
  final String? instagram;
  final String? supportHours;

  bool get isEmpty =>
      phone == null &&
      whatsapp == null &&
      email == null &&
      address == null &&
      website == null &&
      facebook == null &&
      instagram == null;

  static String? _text(Object? v) {
    final s = v?.toString().trim();
    return s == null || s.isEmpty ? null : s;
  }

  factory ContactInfoModel.fromJson(Map<String, dynamic> json) {
    // Tolerate a `{ data: {...} }` / `{ contact: {...} }` envelope and a
    // `socials` sub-object for the social links.
    final body = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json['contact'] is Map<String, dynamic>
        ? json['contact'] as Map<String, dynamic>
        : json;
    final socials = body['socials'] is Map<String, dynamic>
        ? body['socials'] as Map<String, dynamic>
        : body['social'] is Map<String, dynamic>
        ? body['social'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return ContactInfoModel(
      phone: _text(
        body['phone'] ?? body['phoneNumber'] ?? body['contactPhone'],
      ),
      whatsapp: _text(body['whatsapp'] ?? body['whatsappNumber']),
      email: _text(
        body['email'] ?? body['supportEmail'] ?? body['contactEmail'],
      ),
      address: _text(body['address']),
      website: _text(body['website'] ?? body['url']),
      facebook: _text(body['facebook'] ?? socials['facebook']),
      instagram: _text(body['instagram'] ?? socials['instagram']),
      supportHours: _text(
        body['supportHours'] ?? body['hours'] ?? body['workingHours'],
      ),
    );
  }
}
