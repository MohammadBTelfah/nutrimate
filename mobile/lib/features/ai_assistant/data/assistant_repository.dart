import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../../body_composition/domain/body_report.dart';
import '../domain/assistant.dart';

abstract interface class AssistantRepository {
  Future<PhotoEstimate> mealPhoto(Uint8List bytes, String filename, String lang);
  Future<String> chat(List<ChatMessage> messages, {required String date, String? time, required String lang});
  Future<WeeklyInsight> insights({required String to, required String lang});
  Future<ReportExplanation> explainReport(String reportId, String lang);
  Future<FoodSwapResult> foodSwap({required String food, double? amount, String? unit, required String lang});
}

final assistantRepositoryProvider = Provider<AssistantRepository>((ref) => ApiAssistantRepository(ref.watch(dioProvider)));

/// AI answers can take longer than the default receive timeout.
final _aiOptions = Options(receiveTimeout: const Duration(seconds: 120), sendTimeout: const Duration(seconds: 60));

class ApiAssistantRepository implements AssistantRepository {
  ApiAssistantRepository(this._dio);
  final Dio _dio;

  Future<T> _call<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  @override
  Future<PhotoEstimate> mealPhoto(Uint8List bytes, String filename, String lang) => _call(() async {
        final r = await _dio.post<Map<String, dynamic>>(
          '/assistant/meal-photo',
          queryParameters: {'lang': lang},
          options: _aiOptions,
          data: FormData.fromMap({'file': MultipartFile.fromBytes(bytes, filename: filename)}),
        );
        return PhotoEstimate.fromJson(r.data!);
      });

  @override
  Future<String> chat(List<ChatMessage> messages, {required String date, String? time, required String lang}) => _call(() async {
        final r = await _dio.post<Map<String, dynamic>>('/assistant/chat', data: {
          'messages': [for (final m in messages) m.toJson()],
          'date': date,
          'time': ?time,
          'lang': lang,
        }, options: _aiOptions);
        return r.data!['reply'] as String;
      });

  @override
  Future<ReportExplanation> explainReport(String reportId, String lang) => _call(() async {
        final r = await _dio.post<Map<String, dynamic>>('/assistant/body-report/$reportId/explain', data: {'lang': lang}, options: _aiOptions);
        return ReportExplanation.fromJson(r.data!);
      });

  @override
  Future<FoodSwapResult> foodSwap({required String food, double? amount, String? unit, required String lang}) => _call(() async {
        final r = await _dio.post<Map<String, dynamic>>('/assistant/food-swap',
            data: {'food': food, 'amount': ?amount, 'unit': ?unit, 'lang': lang}, options: _aiOptions);
        return FoodSwapResult.fromJson(r.data!);
      });

  @override
  Future<WeeklyInsight> insights({required String to, required String lang}) => _call(() async {
        final r = await _dio.post<Map<String, dynamic>>('/assistant/insights', data: {'to': to, 'lang': lang}, options: _aiOptions);
        return WeeklyInsight.fromJson(r.data!);
      });
}
