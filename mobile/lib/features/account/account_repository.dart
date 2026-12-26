import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_failure.dart';

abstract interface class AccountRepository {
  /// Permanently deletes the signed-in account and all of its data on the server.
  Future<void> delete();
}

final accountRepositoryProvider = Provider<AccountRepository>((ref) => ApiAccountRepository(ref.watch(dioProvider)));

class ApiAccountRepository implements AccountRepository {
  ApiAccountRepository(this._dio);
  final Dio _dio;

  @override
  Future<void> delete() async {
    try {
      await _dio.delete<void>('/account');
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }
}

/// What this phone keeps for an account besides the offline copies: reminder times and ticked shopping items.
Future<void> clearAccountPrefs(SharedPreferences prefs) async {
  for (final key in prefs.getKeys().toList()) {
    if (key == 'reminder_settings' || key.startsWith('shopping_')) await prefs.remove(key);
  }
}
