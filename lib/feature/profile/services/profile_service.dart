import '../../../core/index.dart';
import '../models/index.dart';

abstract interface class ProfileService {
  /// `GET /students/me`.
  Future<Result<StudentModel>> fetchProfile();

  /// `PATCH /students/me` — update phone number and/or bio.
  Future<Result<StudentModel>> updateProfile({
    String? phoneNumber,
    String? bio,
  });

  /// `GET /students/me/preferences` — preferred category ids.
  Future<Result<List<int>>> fetchPreferences();

  /// `PUT /students/me/preferences` — replace preferred category ids.
  Future<Result<List<int>>> updatePreferences(List<int> categoryIds);
}
