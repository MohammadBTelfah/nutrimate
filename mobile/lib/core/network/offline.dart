import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/tracking/domain/tracking.dart' show Nutrients, Totals;
import '../locale/locale_controller.dart';

const _cacheKey = 'offline_cache', _queueKey = 'offline_queue';

/// Reads the app keeps a last copy of, so today's plan and logs still open without internet.
const _cachedPaths = ['/plans', '/dashboard', '/meal-logs', '/water', '/fasting', '/profile', '/foods/saved-meals', '/body-reports', '/measurements'];

/// Writes that are queued while offline and sent when the connection is back.
const _queuedPaths = ['/meal-logs', '/water'];
const _maxCached = 80, _maxQueued = 100;

/// Request extra: the logged items with their values, shown until the server has them. Never sent.
const localItemsKey = 'localItems';

Map<String, dynamic> _totals(Iterable<Map<dynamic, dynamic>> items) =>
    Totals.sum(items.map((i) => Nutrients.fromJson(i.cast<String, dynamic>()))).toJson();

bool isNetworkError(DioException e) => switch (e.type) {
      DioExceptionType.connectionError || DioExceptionType.connectionTimeout || DioExceptionType.sendTimeout => true,
      DioExceptionType.unknown => e.error != null && e.response == null,
      _ => false,
    };

/// "time" is left out: the dashboard sends the current minute, and one copy per day is enough.
String _key(RequestOptions o) {
  final q = o.queryParameters.entries.where((e) => e.key != 'time').toList()..sort((a, b) => a.key.compareTo(b.key));
  return '${o.path}?${q.map((e) => '${e.key}=${e.value}').join('&')}';
}

/// On-device copy of recent reads plus the queue of offline writes. Cleared on sign-out.
class OfflineStore {
  OfflineStore(this._prefs) {
    pending.value = _queue().length;
  }
  final SharedPreferences _prefs;

  /// True after a request failed for lack of connection, until one succeeds.
  final offline = ValueNotifier(false);

  /// Number of queued writes.
  final pending = ValueNotifier(0);

  /// Bumped after queued writes were sent, so screens can reload.
  final synced = ValueNotifier(0);

  Map<String, dynamic> _cache() {
    try {
      return (jsonDecode(_prefs.getString(_cacheKey) ?? '{}') as Map).cast<String, dynamic>();
    } catch (_) {
      return {};
    }
  }

  List<Map<String, dynamic>> _queue() {
    try {
      return [for (final e in jsonDecode(_prefs.getString(_queueKey) ?? '[]') as List) (e as Map).cast<String, dynamic>()];
    } catch (_) {
      return [];
    }
  }

  Object? read(String key) => (_cache()[key] as Map?)?['data'];

  Future<void> write(String key, Object? data) async {
    final c = _cache()..remove(key);
    c[key] = {'t': DateTime.now().millisecondsSinceEpoch, 'data': data};
    // Keep only the newest entries.
    final keys = c.keys.toList();
    for (final k in keys.take((keys.length - _maxCached).clamp(0, keys.length))) {
      c.remove(k);
    }
    await _prefs.setString(_cacheKey, jsonEncode(c));
  }

  Future<bool> enqueue(Map<String, dynamic> request) async {
    final q = _queue();
    if (q.length >= _maxQueued) return false;
    q.add(request);
    await _prefs.setString(_queueKey, jsonEncode(q));
    pending.value = q.length;
    return true;
  }

  List<Map<String, dynamic>> get queued => _queue();

  Future<void> setQueue(List<Map<String, dynamic>> q) async {
    await _prefs.setString(_queueKey, jsonEncode(q));
    pending.value = q.length;
  }

  Future<void> clear() async {
    await _prefs.remove(_cacheKey);
    await _prefs.remove(_queueKey);
    pending.value = 0;
    offline.value = false;
  }
}

final offlineStoreProvider = Provider<OfflineStore>((ref) => OfflineStore(ref.watch(sharedPrefsProvider)));

/// Serves cached reads and queues meal/water logs when there is no connection.
class OfflineInterceptor extends Interceptor {
  OfflineInterceptor(this._store, this._replay);
  final OfflineStore _store;

  /// Sends one queued request without this interceptor (no loops).
  final Future<void> Function(Map<String, dynamic> request) _replay;
  bool _flushing = false;
  var _seq = 0;

  bool _cached(RequestOptions o) => o.method == 'GET' && _cachedPaths.any((p) => o.path == p || o.path.startsWith('$p/'));
  bool _queued(RequestOptions o) => o.method == 'POST' && _queuedPaths.contains(o.path);

  @override
  Future<void> onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) async {
    _store.offline.value = false;
    if (_cached(response.requestOptions)) await _store.write(_key(response.requestOptions), response.data);
    handler.next(response);
    if (_store.pending.value > 0) flush();
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final o = err.requestOptions;
    if (!isNetworkError(err)) return handler.next(err);
    _store.offline.value = true;
    if (_cached(o)) {
      final data = _store.read(_key(o));
      if (data != null) return handler.resolve(Response(requestOptions: o, data: data, statusCode: 200, headers: Headers.fromMap({'x-offline': ['1']})));
    }
    if (_queued(o) && o.data is Map) {
      final body = Map<String, dynamic>.from(o.data as Map);
      if (await _store.enqueue({'path': o.path, 'data': body})) {
        return handler.resolve(Response(requestOptions: o, data: await _optimistic(o.path, body, o.extra[localItemsKey] as List?), statusCode: 201));
      }
    }
    handler.next(err);
  }

  /// What the server would answer, built locally, and folded into the cached day so screens show it.
  Future<Map<String, dynamic>> _optimistic(String path, Map<String, dynamic> body, List<dynamic>? localItems) async {
    final id = 'pending-${DateTime.now().microsecondsSinceEpoch}-${_seq++}';
    final date = body['date'] as String;
    if (path == '/water') {
      final key = '/water?date=$date';
      final day = Map<String, dynamic>.from((_store.read(key) as Map?) ?? {'date': date, 'totalMl': 0, 'goalMl': null, 'entries': []});
      final ml = (body['ml'] as num).toInt();
      day['totalMl'] = (day['totalMl'] as num) + ml;
      day['entries'] = [...(day['entries'] as List? ?? []), {'id': id, 'ml': ml, 'at': DateTime.now().toUtc().toIso8601String()}];
      await _store.write(key, day);
      await _foldIntoDashboard(date, waterMl: ml);
      return _asJson(day);
    }
    final items = [
      for (final i in (localItems ?? body['items'] as List? ?? []).cast<Map>()) {'basis': 'user', ...i.cast<String, dynamic>()},
    ];
    final log = {
      'id': id,
      'date': date,
      'status': body['status'],
      'planMealId': body['planMealId'],
      'name': body['name'],
      'time': body['time'],
      'notes': body['notes'],
      'choices': body['choices'] ?? [],
      'items': items,
      'totals': _totals(items),
    };
    final key = '/meal-logs?date=$date';
    Map<dynamic, dynamic>? replaced;
    if (_store.read(key) case final Map cached) {
      final day = Map<String, dynamic>.from(cached);
      if (body['planMealId'] != null) {
        replaced = (day['logs'] as List? ?? []).cast<Map>().where((l) => l['planMealId'] == body['planMealId']).firstOrNull;
      }
      day['logs'] = [
        for (final l in (day['logs'] as List? ?? []).cast<Map>())
          if (body['planMealId'] == null || l['planMealId'] != body['planMealId']) l,
        log,
      ];
      day['consumed'] = _totals([
        for (final l in (day['logs'] as List).cast<Map>())
          if (l['status'] == 'eaten') ...(l['items'] as List? ?? []).cast<Map>(),
      ]);
      await _store.write(key, day);
    }
    await _foldIntoDashboard(date, log: log, replaced: replaced);
    return _asJson(log);
  }

  /// Adds an offline record to the saved dashboard, so the home screen counts it too.
  Future<void> _foldIntoDashboard(String date, {int waterMl = 0, Map<dynamic, dynamic>? log, Map<dynamic, dynamic>? replaced}) async {
    final key = '/dashboard?date=$date';
    final saved = _store.read(key);
    if (saved is! Map) return;
    final d = _asJson(saved.cast<String, dynamic>());
    final water = d['water'] as Map<String, dynamic>, meals = d['meals'] as Map<String, dynamic>, consumed = d['consumed'] as Map<String, dynamic>;
    water['totalMl'] = (water['totalMl'] as num) + waterMl;
    for (final (l, sign) in [(replaced, -1), (log, 1)]) {
      if (l == null) continue;
      final status = l['status'] as String;
      meals[status] = (meals[status] as num? ?? 0) + sign;
      if (status != 'eaten') continue;
      if (l['planMealId'] != null) meals['eatenPlanned'] = (meals['eatenPlanned'] as num? ?? 0) + sign;
      for (final MapEntry(key: k, value: v) in _totals((l['items'] as List).cast<Map>()).entries) {
        final sum = (consumed[k] as num? ?? 0) + sign * (v as num);
        consumed[k] = k == 'incompleteItems' ? sum : (sum * 10).round() / 10;
      }
    }
    final target = (d['targets'] as Map?)?['calories'] as num?;
    if (target != null) d['remainingCalories'] = ((target - (consumed['calories'] as num? ?? 0)) * 10).round() / 10;
    if (log?['planMealId'] != null && (d['upcomingMeal'] as Map?)?['id'] == log!['planMealId']) d['upcomingMeal'] = null;
    await _store.write(key, d);
  }

  /// Same shape and types as a server reply.
  static Map<String, dynamic> _asJson(Map<String, dynamic> m) => jsonDecode(jsonEncode(m)) as Map<String, dynamic>;

  /// Sends queued writes in order; stops at the first connection failure, drops ones the server rejects.
  Future<void> flush() async {
    if (_flushing) return;
    _flushing = true;
    var sent = false;
    try {
      final q = _store.queued;
      while (q.isNotEmpty) {
        try {
          await _replay(q.first);
          sent = true;
        } on DioException catch (e) {
          if (isNetworkError(e) || (e.response?.statusCode ?? 0) >= 500) break;
          // 4xx: the server refused it (e.g. a meal no longer in the plan); keep the rest going.
        }
        q.removeAt(0);
        await _store.setQueue(q);
      }
    } finally {
      _flushing = false;
      if (sent) _store.synced.value++;
    }
  }
}
