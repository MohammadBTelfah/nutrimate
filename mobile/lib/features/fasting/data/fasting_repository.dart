import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../domain/fast.dart';

abstract interface class FastingRepository {
  Future<FastingState> state();
  Future<Fast> start(int targetHours, {DateTime? startedAt});
  Future<Fast> end(String id);
  Future<void> delete(String id);
}

final fastingRepositoryProvider = Provider<FastingRepository>((ref) => ApiFastingRepository(ref.watch(dioProvider)));

class ApiFastingRepository implements FastingRepository {
  ApiFastingRepository(this._dio);
  final Dio _dio;

  Future<T> _call<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  @override
  Future<FastingState> state() => _call(() async => FastingState.fromJson((await _dio.get<Map<String, dynamic>>('/fasting')).data!));

  @override
  Future<Fast> start(int targetHours, {DateTime? startedAt}) => _call(() async => Fast.fromJson((await _dio.post<Map<String, dynamic>>(
        '/fasting',
        data: {'targetHours': targetHours, if (startedAt != null) 'startedAt': startedAt.toUtc().toIso8601String()},
      ))
          .data!));

  @override
  Future<Fast> end(String id) => _call(() async => Fast.fromJson((await _dio.post<Map<String, dynamic>>('/fasting/$id/end', data: {})).data!));

  @override
  Future<void> delete(String id) => _call(() => _dio.delete<void>('/fasting/$id'));
}
