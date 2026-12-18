import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../domain/body_report.dart';

abstract interface class BodyReportsRepository {
  Future<List<BodyReport>> list();
  Future<BodyReport> get(String id);

  /// Uploads a PDF/JPEG/PNG. Returns immediately with status `extracting`.
  Future<BodyReport> upload(Uint8List bytes, String filename);
  Future<BodyReport> retry(String id);
  Future<BodyReport> confirm(String id, ReportDraft draft);

  /// Measurements typed in by the user (no file, no AI); saved as confirmed.
  Future<BodyReport> createManual(ReportDraft draft);

  /// Short-lived signed URL of the original report.
  Future<Uri> fileUrl(String id);
  Future<void> delete(String id);
}

final bodyReportsRepositoryProvider =
    Provider<BodyReportsRepository>((ref) => ApiBodyReportsRepository(ref.watch(dioProvider)));

class ApiBodyReportsRepository implements BodyReportsRepository {
  ApiBodyReportsRepository(this._dio);
  final Dio _dio;

  Future<T> _call<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<BodyReport> _report(Future<Response<Map<String, dynamic>>> req) =>
      _call(() async => BodyReport.fromJson((await req).data!));

  @override
  Future<List<BodyReport>> list() => _call(() async {
        final res = await _dio.get<List<dynamic>>('/body-reports');
        return [for (final j in res.data!) BodyReport.fromJson(j as Map<String, dynamic>)];
      });

  @override
  Future<BodyReport> get(String id) => _report(_dio.get('/body-reports/$id'));

  @override
  Future<BodyReport> upload(Uint8List bytes, String filename) => _report(_dio.post(
        '/body-reports',
        data: FormData.fromMap({'file': MultipartFile.fromBytes(bytes, filename: filename)}),
        options: Options(sendTimeout: const Duration(seconds: 90)),
      ));

  @override
  Future<BodyReport> retry(String id) => _report(_dio.post('/body-reports/$id/retry'));

  @override
  Future<BodyReport> confirm(String id, ReportDraft draft) =>
      _report(_dio.post('/body-reports/$id/confirm', data: draft.toJson()));

  @override
  Future<BodyReport> createManual(ReportDraft draft) =>
      _report(_dio.post('/body-reports/manual', data: draft.toJson()));

  @override
  Future<Uri> fileUrl(String id) => _call(() async {
        final res = await _dio.get<Map<String, dynamic>>('/body-reports/$id/file');
        final uri = Uri.parse(res.data!['url'] as String);
        if (uri.scheme != 'https') throw const ApiFailure(ApiFailureKind.unknown);
        return uri;
      });

  @override
  Future<void> delete(String id) => _call(() => _dio.delete<void>('/body-reports/$id'));
}
