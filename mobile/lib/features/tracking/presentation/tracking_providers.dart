import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/tracking_repository.dart';
import '../domain/tracking.dart';

/// "Today" in the user's local time zone; overridable in tests.
final clockProvider = Provider<DateTime Function()>((_) => DateTime.now);

final todayProvider = Provider.autoDispose<String>((ref) => localDay(ref.watch(clockProvider)()));

final dashboardProvider = FutureProvider.autoDispose<Dashboard>((ref) {
  final now = ref.watch(clockProvider)();
  return ref.watch(trackingRepositoryProvider).dashboard(localDay(now), localTime(now));
});

final adherenceProvider = FutureProvider.autoDispose<Adherence>(
  (ref) => ref.watch(trackingRepositoryProvider).adherence(ref.watch(todayProvider)),
);

final dayLogsProvider = FutureProvider.autoDispose.family<DayLogs, String>(
  (ref, date) => ref.watch(trackingRepositoryProvider).day(date),
);

final waterDayProvider = FutureProvider.autoDispose.family<WaterDay, String>(
  (ref, date) => ref.watch(trackingRepositoryProvider).water(date),
);

final savedMealsProvider = FutureProvider.autoDispose<List<SavedMeal>>(
  (ref) => ref.watch(trackingRepositoryProvider).savedMeals(),
);

void invalidateDay(WidgetRef ref, String date) {
  ref.invalidate(dayLogsProvider(date));
  ref.invalidate(waterDayProvider(date));
  ref.invalidate(dashboardProvider);
}
