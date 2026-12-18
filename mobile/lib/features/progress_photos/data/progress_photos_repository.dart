import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';

/// A private progress photo; [url] is a short-lived signed link.
typedef ProgressPhoto = ({String id, String date, String url});

ProgressPhoto _photo(Map<String, dynamic> j) => (id: j['id'] as String, date: j['date'] as String, url: j['url'] as String);

abstract interface class ProgressPhotosRepository {
  Future<List<ProgressPhoto>> list();
  Future<ProgressPhoto> upload(Uint8List bytes, String filename, String date);
  Future<void> delete(String id);
}

final progressPhotosRepositoryProvider = Provider<ProgressPhotosRepository>((ref) => ApiProgressPhotosRepository(ref.watch(dioProvider)));

final progressPhotosProvider = FutureProvider.autoDispose<List<ProgressPhoto>>((ref) => ref.watch(progressPhotosRepositoryProvider).list());

class ApiProgressPhotosRepository implements ProgressPhotosRepository {
  ApiProgressPhotosRepository(this._dio);
  final Dio _dio;

  Future<T> _call<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  @override
  Future<List<ProgressPhoto>> list() => _call(() async {
        final r = await _dio.get<List<dynamic>>('/progress-photos');
        return [for (final j in r.data!) _photo(j as Map<String, dynamic>)];
      });

  @override
  Future<ProgressPhoto> upload(Uint8List bytes, String filename, String date) => _call(() async {
        final r = await _dio.post<Map<String, dynamic>>(
          '/progress-photos',
          queryParameters: {'date': date},
          options: Options(sendTimeout: const Duration(seconds: 60)),
          data: FormData.fromMap({'file': MultipartFile.fromBytes(bytes, filename: filename)}),
        );
        return _photo(r.data!);
      });

  @override
  Future<void> delete(String id) => _call(() => _dio.delete<void>('/progress-photos/$id'));
}
