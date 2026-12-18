import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/locale/locale_controller.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/theme_mode_controller.dart';
import '../features/auth/data/supabase_auth_repository.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/reminders/presentation/reminders_providers.dart';
import '../features/widget/home_widget_sync.dart';
import '../l10n/app_localizations.dart';
import 'router.dart';

class NutriMateApp extends ConsumerWidget {
  const NutriMateApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watched here (always visible) so reminders stay in sync on every screen.
    if (ref.watch(authStageProvider).value == AuthStage.signedIn) {
      ref.watch(reminderSyncProvider);
      ref.watch(homeWidgetSyncProvider);
    }
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(themeModeProvider),
      scrollBehavior: const SmoothScrollBehavior(),
      locale: ref.watch(localeControllerProvider),
      supportedLocales: supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      routerConfig: ref.watch(routerProvider),
    );
  }
}


