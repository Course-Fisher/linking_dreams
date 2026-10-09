import 'dart:io';

import 'package:dio/dio.dart';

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
    String? name,
    String? phoneNumber,
    String? whatsappNumber,
    String? bio,
    String? academic,
    DateTime? dateOfBirth,
    String? address,
  }) {
    return _apiClient.patch<StudentModel>(
      ApiEndpoints.studentsMe,
      data: {
        'name': ?name,
        'phoneNumber': ?phoneNumber,
        'whatsappNumber': ?whatsappNumber,
        'bio': ?bio,
        'academic': ?academic,
        if (dateOfBirth != null)
          'dateOfBirth': dateOfBirth.toIso8601String().substring(0, 10),
        'address': ?address,
      },
      parser: (json) => StudentModel.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<Result<StudentModel>> uploadAvatar(File file) async {
    final form = FormData.fromMap({
      'file': await MultipartFile.fromFile(
        file.path,
        filename: file.uri.pathSegments.last,
        contentType: MultipartFile.lookupMediaType(file.path),
      ),
    });
    return _apiClient.post<StudentModel>(
      ApiEndpoints.studentsMeAvatar,
      data: form,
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
