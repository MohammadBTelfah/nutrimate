import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../domain/health_profile.dart';

abstract interface class ProfileRepository {
  /// Returns null when the user hasn't completed onboarding yet.
  Future<ProfileBundle?> fetch();
  Future<ProfileBundle> save(HealthProfile profile);
}

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ApiProfileRepository(ref.watch(dioProvider)),
);

class ApiProfileRepository implements ProfileRepository {
  ApiProfileRepository(this._dio);
  final Dio _dio;

  @override
  Future<ProfileBundle?> fetch() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>('/profile');
      return ProfileBundle.fromJson(res.data!);
    } on DioException catch (e) {
      final f = ApiFailure.fromDio(e);
      if (f.kind == ApiFailureKind.notFound) return null;
      throw f;
    }
  }

  @override
  Future<ProfileBundle> save(HealthProfile profile) async {
    try {
      final res = await _dio.put<Map<String, dynamic>>('/profile', data: profile.toJson());
      return ProfileBundle.fromJson(res.data!);
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }
}
