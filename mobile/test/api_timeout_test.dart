import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrimate/core/locale/locale_controller.dart';
import 'package:nutrimate/core/network/api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('waits 90 s for a sleeping server, but notices a missing connection sooner', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      tokenProviderProvider.overrideWithValue(() async => null),
    ]);
    addTearDown(c.dispose);
    final o = c.read(dioProvider).options;
    expect(o.receiveTimeout, const Duration(seconds: 90));
    expect(o.connectTimeout, const Duration(seconds: 15));
  });
}
