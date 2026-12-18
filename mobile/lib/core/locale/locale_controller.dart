import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const supportedLocales = [Locale('ar'), Locale('en')];
const _prefKey = 'app_locale';

final sharedPrefsProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('Override in main()'),
);

/// Persists the user's language choice. Defaults to Arabic.
class LocaleController extends Notifier<Locale> {
  @override
  Locale build() {
    final code = ref.watch(sharedPrefsProvider).getString(_prefKey);
    return supportedLocales.firstWhere(
      (l) => l.languageCode == code,
      orElse: () => supportedLocales.first,
    );
  }

  Future<void> setLocale(Locale locale) async {
    if (!supportedLocales.contains(locale)) return;
    state = locale;
    await ref.read(sharedPrefsProvider).setString(_prefKey, locale.languageCode);
  }

  Future<void> toggle() =>
      setLocale(state.languageCode == 'ar' ? const Locale('en') : const Locale('ar'));
}

final localeControllerProvider =
    NotifierProvider<LocaleController, Locale>(LocaleController.new);
