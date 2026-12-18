import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../nutrition_plans/presentation/plan_widgets.dart';
import '../domain/tracking.dart';

String unitName(AppLocalizations t, String? unit) => switch (unit) {
      'g' => t.unitG,
      'ml' => t.unitMl,
      'piece' => t.unitPiece,
      'tbsp' => t.unitTbsp,
      'tsp' => t.unitTsp,
      'cup' => t.unitCup,
      'slice' => t.unitSlice,
      'serving' => t.unitServing,
      null => '',
      _ => unit,
    };

/// Where an item's numbers come from, in the user's words.
String basisLabel(AppLocalizations t, String basis) => switch (basis) {
      'verified' => t.basisVerified,
      'database' => t.basisDatabase,
      'custom' => t.basisCustom,
      'plan' => t.basisPlan,
      'estimate' => t.basisEstimate,
      _ => t.basisUser,
    };

String sourceText(AppLocalizations t, String source) => source == 'USER_ENTERED' ? t.sourceUser : source;

/// "kcal · P · C · F", unknown values shown as "—".
String nutrientLine(BuildContext context, Nutrients n) {
  final t = AppLocalizations.of(context);
  String g(double? v) => v == null ? '—' : t.gramsValue(fmtNum(context, v));
  return [
    n.calories == null ? '— ${t.unitKcalShort}' : t.kcalValue(fmtNum(context, n.calories)),
    '${t.protein} ${g(n.proteinG)}',
    '${t.carbs} ${g(n.carbsG)}',
    '${t.fat} ${g(n.fatG)}',
  ].join(' · ');
}

String totalsLine(BuildContext context, Totals x) =>
    nutrientLine(context, Nutrients(calories: x.calories, proteinG: x.proteinG, carbsG: x.carbsG, fatG: x.fatG));

/// Shown when some items had no data, so the totals are a lower bound.
class IncompleteNote extends StatelessWidget {
  const IncompleteNote({super.key, required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    if (count == 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        AppLocalizations.of(context).incompleteTotals(count),
        key: const Key('incompleteNote'),
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}

class LogStatusChip extends StatelessWidget {
  const LogStatusChip({super.key, required this.status});
  final LogStatus status;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final (label, icon, color) = switch (status) {
      LogStatus.eaten => (t.statusEaten, Icons.check_circle_outline, scheme.primary),
      LogStatus.skipped => (t.statusSkipped, Icons.block, scheme.outline),
      LogStatus.later => (t.statusLater, Icons.schedule, scheme.tertiary),
    };
    return Chip(
      avatar: Icon(icon, size: 18, color: color),
      label: Text(label),
      labelStyle: TextStyle(color: color, fontWeight: FontWeight.w600),
      side: BorderSide(color: color),
      visualDensity: VisualDensity.compact,
    );
  }
}
