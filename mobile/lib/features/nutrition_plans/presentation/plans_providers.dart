import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/plans_repository.dart';
import '../domain/nutrition_plan.dart';

final plansListProvider = FutureProvider.autoDispose<List<PlanSummary>>(
  (ref) => ref.watch(plansRepositoryProvider).list(),
);

final planProvider = FutureProvider.autoDispose.family<NutritionPlan, String>(
  (ref, id) => ref.watch(plansRepositoryProvider).get(id),
);

final activePlanProvider = FutureProvider.autoDispose<NutritionPlan?>(
  (ref) => ref.watch(plansRepositoryProvider).active(),
);

/// Refresh everything that shows plan data after a change.
void invalidatePlans(WidgetRef ref, [String? id]) {
  ref.invalidate(plansListProvider);
  ref.invalidate(activePlanProvider);
  if (id != null) ref.invalidate(planProvider(id));
}
