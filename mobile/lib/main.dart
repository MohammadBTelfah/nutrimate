import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'core/auth/secure_session_storage.dart';
import 'core/config/env.dart';
import 'core/locale/locale_controller.dart';
import 'features/reminders/data/notifier.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!Env.isSupabaseConfigured) {
    throw StateError(
      'Supabase is not configured. Run with --dart-define-from-file=env/dev.json',
    );
  }

  final prefs = await SharedPreferences.getInstance();
  // The session lives in the Keystore/Keychain, not plain prefs. Deep links handled automatically.
  await Supabase.initialize(
    url: Env.supabaseUrl,
    publishableKey: Env.supabaseAnonKey,
    authOptions: FlutterAuthClientOptions(localStorage: SecureSessionStorage.forUrl(Env.supabaseUrl, prefs)),
  );
  final notifier = LocalNotifier();
  await notifier.init();

  runApp(
    ProviderScope(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        notifierProvider.overrideWithValue(notifier),
      ],
      child: const NutriMateApp(),
    ),
  );
}
