import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../locale/locale_controller.dart';

const _prefKey = 'theme_mode';

/// Light, dark or follow the phone; stored on this device.
class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.values.asNameMap()[ref.watch(sharedPrefsProvider).getString(_prefKey)] ?? ThemeMode.system;

  Future<void> set(ThemeMode mode) async {
    state = mode;
    await ref.read(sharedPrefsProvider).setString(_prefKey, mode.name);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);
