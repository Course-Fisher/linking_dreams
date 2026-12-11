import 'dart:io';

import '../../../core/index.dart';
import '../models/index.dart';

abstract interface class ProfileService {
  /// `GET /students/me`.
  Future<Result<StudentModel>> fetchProfile();

  /// `PATCH /students/me` — update any of the editable fields. Only the
  /// non-null arguments are sent; [dateOfBirth] goes as `YYYY-MM-DD`.
  /// [academic] and [occupation] are `value`s from [fetchOptions].
  Future<Result<StudentModel>> updateProfile({
    String? name,
    String? phoneNumber,
    String? whatsappNumber,
    String? bio,
    String? academic,
    String? occupation,
    DateTime? dateOfBirth,
    String? currentAddress,
    String? homeAddress,
  });

  /// `GET /students/me/options` — the profile form's dropdown lists.
  Future<Result<ProfileOptions>> fetchOptions();

  /// `POST /students/me/preferences/skip` — the student skipped the interests
  /// screen; the server clears `needsInterests`.
  Future<Result<void>> skipPreferences();

  /// `POST /students/me/avatar` — multipart field `file`, an image.
  Future<Result<StudentModel>> uploadAvatar(File file);

  /// `GET /students/me/preferences` — preferred category ids.
  Future<Result<List<int>>> fetchPreferences();

  /// `PUT /students/me/preferences` — replace preferred category ids.
  Future<Result<List<int>>> updatePreferences(List<int> categoryIds);
}
