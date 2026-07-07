import '../../../core/index.dart';
import '../models/index.dart';
import 'profile_service.dart';

class ProfileServiceImpl implements ProfileService {
  const ProfileServiceImpl(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<Result<StudentModel>> fetchProfile() {
    return _apiClient.get<StudentModel>(
      ApiEndpoints.studentsMe,
      parser: (json) => StudentModel.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<Result<StudentModel>> updateProfile({
    String? phoneNumber,
    String? bio,
  }) {
    return _apiClient.patch<StudentModel>(
      ApiEndpoints.studentsMe,
      data: {'phoneNumber': ?phoneNumber, 'bio': ?bio},
      parser: (json) => StudentModel.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<Result<List<int>>> fetchPreferences() {
    return _apiClient.get<List<int>>(
      ApiEndpoints.studentsMePreferences,
      parser: _parsePreferences,
    );
  }

  @override
  Future<Result<List<int>>> updatePreferences(List<int> categoryIds) {
    return _apiClient.put<List<int>>(
      ApiEndpoints.studentsMePreferences,
      data: {'categoryIds': categoryIds},
      parser: _parsePreferences,
    );
  }

  /// Extracts category ids from the several shapes the backend might return:
  /// a bare `[1, 4]`, a `{ "categoryIds": [1, 4] }` wrapper, or a list of
  /// category objects `[{ "id": 1 }, ...]`.
  List<int> _parsePreferences(dynamic json) {
    final list = switch (json) {
      List<dynamic> l => l,
      {'categoryIds': final List<dynamic> l} => l,
      {'data': final List<dynamic> l} => l,
      _ => const <dynamic>[],
    };
    return list
        .map((e) => e is Map<String, dynamic> ? e['id'] : e)
        .whereType<int>()
        .toList();
  }
}
