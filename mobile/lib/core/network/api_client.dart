import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/data/supabase_auth_repository.dart';
import '../config/env.dart';
import 'offline.dart';

/// Supplies the current Supabase access token (auto-refreshed by the SDK).
typedef TokenProvider = Future<String?> Function();

final tokenProviderProvider = Provider<TokenProvider>(
  (ref) => ref.watch(authRepositoryProvider).accessToken,
);

BaseOptions _options() => BaseOptions(
      baseUrl: Env.apiBaseUrl,
      connectTimeout: const Duration(seconds: 15),
      // The free server sleeps when idle; the first reply can take over a minute while it wakes.
      receiveTimeout: const Duration(seconds: 90),
      headers: {'Accept': 'application/json'},
    );

final dioProvider = Provider<Dio>((ref) {
  final token = ref.watch(tokenProviderProvider);
  // Replays queued offline writes without the offline layer (no loops).
  final plain = Dio(_options())..interceptors.add(AuthInterceptor(token));
  final dio = Dio(_options());
  dio.interceptors.add(AuthInterceptor(token));
  dio.interceptors.add(OfflineInterceptor(
    ref.watch(offlineStoreProvider),
    (r) => plain.post<void>(r['path'] as String, data: r['data']),
  ));
  return dio;
});

class AuthInterceptor extends Interceptor {
  AuthInterceptor(this._token);
  final TokenProvider _token;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final token = await _token();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }
}
