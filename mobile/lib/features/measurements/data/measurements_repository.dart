import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../domain/measurement.dart';

abstract interface class MeasurementsRepository {
  /// [from] null = all time.
  Future<Series> series(String metric, String? from);
  Future<void> create(NewMeasurement m);
  Future<void> delete(String id);
}

final measurementsRepositoryProvider =
    Provider<MeasurementsRepository>((ref) => ApiMeasurementsRepository(ref.watch(dioProvider)));

class ApiMeasurementsRepository implements MeasurementsRepository {
  ApiMeasurementsRepository(this._dio);
  final Dio _dio;

  Future<T> _call<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  @override
  Future<Series> series(String metric, String? from) => _call(() async => Series.fromJson((await _dio.get<Map<String, dynamic>>(
        '/measurements/series',
        queryParameters: {'metric': metric, 'from': ?from},
      ))
          .data!));

  @override
  Future<void> create(NewMeasurement m) => _call(() => _dio.post<void>('/measurements', data: m.toJson()));

  @override
  Future<void> delete(String id) => _call(() => _dio.delete<void>('/measurements/$id'));
}
