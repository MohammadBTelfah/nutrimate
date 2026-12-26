import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/data/supabase_auth_repository.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/auth/presentation/forgot_password_screen.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/reset_password_screen.dart';
import '../features/auth/presentation/signup_screen.dart';
import '../features/body_composition/presentation/body_reports_screen.dart';
import '../features/body_composition/presentation/compare_visits_screen.dart';
import '../features/body_composition/presentation/manual_report_screen.dart';
import '../features/body_composition/presentation/report_detail_screen.dart';
import '../features/dashboard/presentation/home_screen.dart';
import '../features/tracking/presentation/log_meal_screen.dart';
import '../features/tracking/presentation/water_screen.dart';
import '../features/measurements/presentation/progress_screen.dart';
import '../features/nutrition_plans/presentation/compare_screen.dart';
import '../features/account/delete_account_screen.dart';
import '../features/nutrition_plans/presentation/manual_plan_screen.dart';
import '../features/nutrition_plans/presentation/plan_detail_screen.dart';
import '../features/nutrition_plans/presentation/plans_screen.dart';
import '../features/nutrition_plans/presentation/schedule_screen.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/profile/presentation/profile_controller.dart';
import '../features/reminders/presentation/reminders_screen.dart';
import '../features/ai_assistant/presentation/assistant_screen.dart';
import '../features/ai_assistant/presentation/weekly_screen.dart';
import '../features/fasting/presentation/fasting_screen.dart';
import '../features/report/presentation/report_screen.dart';
import '../features/progress_photos/presentation/progress_photos_screen.dart';
import '../features/shopping/presentation/shopping_screen.dart';
import 'app_shell.dart';
import 'intro.dart';
import 'redirect.dart';
import 'splash_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(authStageProvider, (_, _) => refresh.value++);
  ref.listen(profileControllerProvider, (_, _) => refresh.value++);
  ref.listen(introDoneProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  final router = GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) => resolveRedirect(
      auth: ref.read(authStageProvider).value ?? AuthStage.unknown,
      profile: ref.read(profileControllerProvider),
      location: state.matchedLocation,
      introDone: ref.read(introDoneProvider),
    ),
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/signup', builder: (_, _) => const SignupScreen()),
      GoRoute(path: '/forgot-password', builder: (_, _) => const ForgotPasswordScreen()),
      GoRoute(path: '/reset-password', builder: (_, _) => const ResetPasswordScreen()),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      ShellRoute(
        builder: (_, state, child) => AppShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(path: '/home', builder: (_, _) => const HomeScreen()),
          GoRoute(path: '/schedule', builder: (_, _) => const ScheduleScreen()),
          GoRoute(path: '/water', builder: (_, _) => const WaterScreen()),
          GoRoute(path: '/progress', builder: (_, _) => const ProgressScreen()),
        ],
      ),
      GoRoute(
        path: '/profile/edit',
        builder: (_, _) => OnboardingScreen(initial: ref.read(profileControllerProvider).value?.profile),
      ),
      GoRoute(path: '/plans', builder: (_, _) => const PlansScreen()),
      // Declared before :id so "compare"/"new" aren't read as plan ids.
      GoRoute(path: '/plans/compare', builder: (_, _) => const CompareScreen()),
      GoRoute(path: '/plans/new', builder: (_, _) => const ManualPlanScreen()),
      GoRoute(
        path: '/plans/:id',
        builder: (_, state) => PlanDetailScreen(planId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/log',
        builder: (_, state) => LogMealScreen(
          planMealId: state.uri.queryParameters['planMealId'],
          name: state.uri.queryParameters['name'],
          time: state.uri.queryParameters['time'],
        ),
      ),
      GoRoute(path: '/account/delete', builder: (_, _) => const DeleteAccountScreen()),
      GoRoute(path: '/reminders', builder: (_, _) => const RemindersScreen()),
      GoRoute(path: '/assistant', builder: (_, _) => const AssistantScreen()),
      GoRoute(path: '/weekly', builder: (_, _) => const WeeklyScreen()),
      GoRoute(path: '/fasting', builder: (_, _) => const FastingScreen()),
      GoRoute(path: '/shopping', builder: (_, _) => const ShoppingScreen()),
      GoRoute(path: '/report', builder: (_, _) => const ReportScreen()),
      GoRoute(path: '/body', builder: (_, _) => const BodyReportsScreen()),
      GoRoute(path: '/photos', builder: (_, _) => const ProgressPhotosScreen()),
      GoRoute(path: '/body/compare', builder: (_, _) => const CompareVisitsScreen()),
      GoRoute(path: '/body/new', builder: (_, _) => const ManualReportScreen()),
      GoRoute(
        path: '/body/:id',
        builder: (_, state) => ReportDetailScreen(reportId: state.pathParameters['id']!),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
