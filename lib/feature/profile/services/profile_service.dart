import 'dart:io';

import '../../../core/index.dart';
import '../models/index.dart';

abstract interface class ProfileService {
  /// `GET /students/me`.
  Future<Result<StudentModel>> fetchProfile();

  /// `PATCH /students/me` — update any of the editable fields. Only the
  /// non-null arguments are sent; [dateOfBirth] goes as `YYYY-MM-DD`.
  Future<Result<StudentModel>> updateProfile({
    String? name,
    String? phoneNumber,
    String? whatsappNumber,
    String? bio,
    String? academic,
    DateTime? dateOfBirth,
    String? address,
  });

  /// `POST /students/me/avatar` — multipart field `file`, an image.
  Future<Result<StudentModel>> uploadAvatar(File file);

  /// `GET /students/me/preferences` — preferred category ids.
  Future<Result<List<int>>> fetchPreferences();

  /// `PUT /students/me/preferences` — replace preferred category ids.
  Future<Result<List<int>>> updatePreferences(List<int> categoryIds);
}
