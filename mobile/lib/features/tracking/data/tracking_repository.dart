import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/offline.dart';
import '../domain/tracking.dart';

abstract interface class TrackingRepository {
  Future<Dashboard> dashboard(String date, String time);
  Future<Adherence> adherence(String date);
  Future<DayLogs> day(String date);
  Future<MealLog> saveLog(LogDraft draft);
  Future<void> deleteLog(String id);
  Future<List<Food>> searchFoods(String query);
  Future<Food> createFood({
    required String name,
    required double servingAmount,
    required String servingUnit,
    required Nutrients nutrients,
    String? source,
  });
  Future<List<SavedMeal>> savedMeals();
  Future<SavedMeal> createSavedMeal(String name, List<LogItem> items);
  Future<void> deleteSavedMeal(String id);
  Future<WaterDay> water(String date);
  Future<WaterDay> addWater(String date, int ml);
  Future<WaterDay> deleteWater(String id);
  Future<void> setWaterGoal(int? goalMl);
  Future<WaterHistory> waterHistory(String from, String to);
}

final trackingRepositoryProvider = Provider<TrackingRepository>((ref) => ApiTrackingRepository(ref.watch(dioProvider)));

class ApiTrackingRepository implements TrackingRepository {
  ApiTrackingRepository(this._dio);
  final Dio _dio;

  Future<T> _call<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<Map<String, dynamic>> _get(String path, [Map<String, dynamic>? q]) =>
      _call(() async => (await _dio.get<Map<String, dynamic>>(path, queryParameters: q)).data!);

  @override
  Future<Dashboard> dashboard(String date, String time) async =>
      Dashboard.fromJson(await _get('/dashboard', {'date': date, 'time': time}));

  @override
  Future<Adherence> adherence(String date) async => Adherence.fromJson(await _get('/dashboard/adherence', {'date': date}));

  @override
  Future<DayLogs> day(String date) async => DayLogs.fromJson(await _get('/meal-logs', {'date': date}));

  @override
  Future<MealLog> saveLog(LogDraft draft) =>
      _call(() async => MealLog.fromJson((await _dio.post<Map<String, dynamic>>(
        '/meal-logs',
        data: draft.toJson(),
        options: Options(extra: {localItemsKey: [for (final i in draft.items) i.toLocalJson()]}),
      ))
          .data!));

  @override
  Future<void> deleteLog(String id) => _call(() => _dio.delete<void>('/meal-logs/$id'));

  @override
  Future<List<Food>> searchFoods(String query) => _call(() async {
        final res = await _dio.get<List<dynamic>>('/foods', queryParameters: {if (query.trim().isNotEmpty) 'q': query.trim()});
        return [for (final f in res.data!) Food.fromJson(f as Map<String, dynamic>)];
      });

  @override
  Future<Food> createFood({
    required String name,
    required double servingAmount,
    required String servingUnit,
    required Nutrients nutrients,
    String? source,
  }) =>
      _call(() async => Food.fromJson((await _dio.post<Map<String, dynamic>>('/foods', data: {
            'name': name,
            'servingAmount': servingAmount,
            'servingUnit': servingUnit,
            ...nutrients.toJson(),
            'source': ?source,
          }))
              .data!));

  @override
  Future<List<SavedMeal>> savedMeals() => _call(() async {
        final res = await _dio.get<List<dynamic>>('/foods/saved-meals');
        return [for (final m in res.data!) SavedMeal.fromJson(m as Map<String, dynamic>)];
      });

  @override
  Future<SavedMeal> createSavedMeal(String name, List<LogItem> items) => _call(() async => SavedMeal.fromJson(
      (await _dio.post<Map<String, dynamic>>('/foods/saved-meals', data: {
        'name': name,
        'items': [for (final i in items) i.toJson()],
      }))
          .data!));

  @override
  Future<void> deleteSavedMeal(String id) => _call(() => _dio.delete<void>('/foods/saved-meals/$id'));

  @override
  Future<WaterDay> water(String date) async => WaterDay.fromJson(await _get('/water', {'date': date}));

  @override
  Future<WaterDay> addWater(String date, int ml) => _call(() async =>
      WaterDay.fromJson((await _dio.post<Map<String, dynamic>>('/water', data: {'date': date, 'ml': ml})).data!));

  @override
  Future<WaterDay> deleteWater(String id) =>
      _call(() async => WaterDay.fromJson((await _dio.delete<Map<String, dynamic>>('/water/$id')).data!));

  @override
  Future<void> setWaterGoal(int? goalMl) => _call(() => _dio.put<void>('/water/goal', data: {'goalMl': goalMl}));

  @override
  Future<WaterHistory> waterHistory(String from, String to) async =>
      WaterHistory.fromJson(await _get('/water/history', {'from': from, 'to': to}));
}
