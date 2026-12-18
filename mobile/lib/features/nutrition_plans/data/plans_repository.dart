import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../domain/nutrition_plan.dart';

abstract interface class PlansRepository {
  Future<List<PlanSummary>> list();
  Future<NutritionPlan> get(String id);

  /// Null when no plan is active.
  Future<NutritionPlan?> active();

  /// Uploads a PDF/JPEG/PNG. Returns immediately with status `extracting`.
  Future<NutritionPlan> upload(Uint8List bytes, String filename);
  Future<NutritionPlan> retry(String id);
  Future<NutritionPlan> confirm(String id, PlanDraft draft, {required bool activate});
  /// Makes [id] the active plan (the current one ends); [startDay] = day 1.
  Future<NutritionPlan> activate(String id, {String? startDay});

  /// A plan typed in by the user (no file, no AI); saved as confirmed.
  Future<NutritionPlan> createManual(PlanDraft draft, {required bool activate});

  /// mealId → "HH:mm", or null to go back to the plan's own time.
  Future<NutritionPlan> updateSchedule(String id, Map<String, String?> times);

  /// Sets which local date counts as day 1 of a multi-day plan.
  Future<NutritionPlan> updateCycle(String id, String start);
  Future<void> delete(String id);

  /// AI calorie estimates for meals with none written; saved on the plan (paid call, cached).
  Future<void> estimate(String id);

  /// A 7-day AI plan modeled on the last dietitian plan (paid call); returns the new plan's id.
  Future<String> generate(String lang);
}

final plansRepositoryProvider = Provider<PlansRepository>((ref) => ApiPlansRepository(ref.watch(dioProvider)));

class ApiPlansRepository implements PlansRepository {
  ApiPlansRepository(this._dio);
  final Dio _dio;

  Future<T> _call<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<NutritionPlan> _plan(Future<Response<Map<String, dynamic>>> req) =>
      _call(() async => NutritionPlan.fromJson((await req).data!));

  @override
  Future<List<PlanSummary>> list() => _call(() async {
        final res = await _dio.get<List<dynamic>>('/plans');
        return [for (final j in res.data!) PlanSummary.fromJson(j as Map<String, dynamic>)];
      });

  @override
  Future<NutritionPlan> get(String id) => _plan(_dio.get('/plans/$id'));

  @override
  Future<NutritionPlan?> active() async {
    try {
      return await _plan(_dio.get('/plans/active'));
    } on ApiFailure catch (f) {
      if (f.kind == ApiFailureKind.notFound) return null;
      rethrow;
    }
  }

  @override
  Future<NutritionPlan> upload(Uint8List bytes, String filename) => _plan(_dio.post(
        '/plans',
        data: FormData.fromMap({'file': MultipartFile.fromBytes(bytes, filename: filename)}),
        options: Options(sendTimeout: const Duration(seconds: 90)),
      ));

  @override
  Future<NutritionPlan> retry(String id) => _plan(_dio.post('/plans/$id/retry'));

  @override
  Future<NutritionPlan> confirm(String id, PlanDraft draft, {required bool activate}) =>
      _plan(_dio.post('/plans/$id/confirm', data: draft.toJson(activate: activate)));

  @override
  Future<NutritionPlan> activate(String id, {String? startDay}) =>
      _plan(_dio.post('/plans/$id/activate', data: {'cycleStart': ?startDay}));

  @override
  Future<NutritionPlan> createManual(PlanDraft draft, {required bool activate}) =>
      _plan(_dio.post('/plans/manual', data: draft.toJson(activate: activate)));

  @override
  Future<NutritionPlan> updateSchedule(String id, Map<String, String?> times) => _plan(_dio.put(
        '/plans/$id/schedule',
        data: {
          'meals': [for (final e in times.entries) {'mealId': e.key, 'time': e.value}],
        },
      ));

  @override
  Future<NutritionPlan> updateCycle(String id, String start) => _plan(_dio.put('/plans/$id/cycle', data: {'start': start}));

  @override
  Future<void> delete(String id) => _call(() => _dio.delete<void>('/plans/$id'));

  @override
  Future<void> estimate(String id) => _call(() => _dio.post<void>(
        '/assistant/plans/$id/estimate',
        options: Options(receiveTimeout: const Duration(seconds: 120)),
      ));

  @override
  Future<String> generate(String lang) => _call(() async {
        final r = await _dio.post<Map<String, dynamic>>(
          '/assistant/plans/generate',
          data: {'lang': lang},
          // A whole week takes a while to write.
          options: Options(receiveTimeout: const Duration(seconds: 300)),
        );
        return r.data!['id'] as String;
      });
}
