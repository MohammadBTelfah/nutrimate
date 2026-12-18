import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../core/network/api_failure.dart';
import '../features/auth/data/supabase_auth_repository.dart';
import '../features/profile/presentation/profile_controller.dart';
import '../core/theme/app_colors.dart';
import '../l10n/app_localizations.dart';
import '../shared/widgets/logo.dart';

/// Opening screen: the logo on the brand cream while the app starts (at least a couple
/// of seconds), or the retry options when the profile fails to load.
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppLocalizations.of(context);
    final profile = ref.watch(profileControllerProvider);

    return Scaffold(
      backgroundColor: AppColors.primary,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: profile.hasError && !profile.isLoading
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(t.profileLoadFailed, style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Text(failureMessage(t, profile.error!), textAlign: TextAlign.center),
                      const SizedBox(height: 24),
                      FilledButton(
                        key: const Key('retryProfile'),
                        onPressed: () => ref.invalidate(profileControllerProvider),
                        child: Text(t.retry),
                      ),
                      TextButton(
                        onPressed: () => ref.read(authRepositoryProvider).signOut(),
                        child: Text(t.signOut),
                      ),
                    ],
                  )
                : Column(
                    key: const Key('intro'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const AppLogo(size: 132)
                          .animate()
                          .fadeIn(duration: 500.ms)
                          .scale(begin: const Offset(0.7, 0.7), curve: Curves.easeOutBack, duration: 700.ms),
                      const SizedBox(height: 28),
                      Text(
                        'NutriMate',
                        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                              color: AppColors.secondary,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                      ).animate().fadeIn(delay: 350.ms, duration: 500.ms).slideY(begin: 0.3, curve: Curves.easeOut),
                      const SizedBox(height: 6),
                      Text(
                        t.appTagline,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: AppColors.green700),
                      ).animate().fadeIn(delay: 650.ms, duration: 500.ms),
                      const SizedBox(height: 40),
                      const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.accent),
                      ).animate().fadeIn(delay: 1000.ms),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
