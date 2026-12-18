import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../domain/nutrition_plan.dart';
import 'plan_review_form.dart';
import 'plans_providers.dart';

/// Type a plan in by hand (no file, no AI). Uses the same form and rules as review.
class ManualPlanScreen extends ConsumerWidget {
  const ManualPlanScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppLocalizations.of(context);
    final blank = NutritionPlan(
      id: '',
      status: PlanStatus.review,
      meals: const [PlanMeal(name: '', items: [PlanItem(name: '')])],
      createdAt: DateTime.now(),
    );
    return Scaffold(
      appBar: AppBar(title: Text(t.manualEntry)),
      body: SafeArea(
        child: PlanReviewForm(
          plan: blank,
          intro: t.manualIntro,
          submit: (repo, draft, activate) => repo.createManual(draft, activate: activate),
          onConfirmed: (saved) {
            invalidatePlans(ref, saved.id);
            context.pushReplacement('/plans/${saved.id}');
          },
        ),
      ),
    );
  }
}
