import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/nutrition_plan.dart';

String fmtNum(BuildContext context, num? v) => v == null
    ? AppLocalizations.of(context).notStated
    : NumberFormat('#,##0.#', Localizations.localeOf(context).toLanguageTag()).format(v);

TimeOfDay? parseHhmm(String? v) {
  if (v == null) return null;
  final p = v.split(':');
  if (p.length != 2) return null;
  final h = int.tryParse(p[0]), m = int.tryParse(p[1]);
  return h == null || m == null ? null : TimeOfDay(hour: h, minute: m);
}

String toHhmm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

String fmtTime(BuildContext context, String? hhmm) {
  final t = parseHhmm(hhmm);
  return t == null ? AppLocalizations.of(context).noTime : MaterialLocalizations.of(context).formatTimeOfDay(t);
}

String planTitle(AppLocalizations t, String? title) => title ?? t.untitledPlan;

class PlanStatusChip extends StatelessWidget {
  const PlanStatusChip({super.key, required this.status, required this.isActive});
  final PlanStatus status;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    if (isActive) {
      return Chip(
        label: Text(t.activeBadge),
        backgroundColor: scheme.primary,
        labelStyle: TextStyle(color: scheme.onPrimary, fontWeight: FontWeight.w600),
      );
    }
    return Chip(
      label: Text(switch (status) {
        PlanStatus.extracting => t.statusExtracting,
        PlanStatus.review => t.statusReview,
        PlanStatus.confirmed => t.statusConfirmed,
        PlanStatus.failed => t.statusFailed,
      }),
      labelStyle: status == PlanStatus.failed ? TextStyle(color: scheme.error) : null,
    );
  }
}

/// Localized text for a consistency flag. [meals] gives names for meal/item indexes.
String issueText(BuildContext context, PlanIssue i, List<PlanMeal> meals) {
  final t = AppLocalizations.of(context);
  final meal = i.mealIndex != null && i.mealIndex! < meals.length ? meals[i.mealIndex!] : null;
  final mealName = meal?.name ?? '';
  final food = meal != null && i.itemIndex != null && i.itemIndex! < meal.items.length
      ? meal.items[i.itemIndex!].name
      : '';
  final parts = (i.detail ?? '').split('/');
  String part(int n) => parts.length > n ? fmtNum(context, num.tryParse(parts[n])) : '';
  return switch (i.code) {
    'MISSING_TIME' => t.issueMissingTime(mealName),
    'MISSING_QUANTITY' => t.issueMissingQuantity(mealName, food),
    'MACRO_CALORIE_MISMATCH' => t.issueMacroMismatch(mealName, part(0), part(1)),
    'DAILY_TOTAL_MISMATCH' => parts.length > 2
        ? t.dayPrefix(int.tryParse(parts[2]) ?? 1, t.issueDailyMismatch(part(0), part(1)))
        : t.issueDailyMismatch(part(0), part(1)),
    'ALLERGY_CONFLICT' => t.issueAllergy(mealName, food, i.detail ?? ''),
    'NO_MEALS' => t.issueNoMeals,
    _ => i.code,
  };
}

/// Banner listing AI notes and consistency flags. Allergy flags come first.
class PlanFlags extends StatelessWidget {
  const PlanFlags({super.key, required this.plan, this.showWarnings = true});
  final NutritionPlan plan;
  final bool showWarnings;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final allergies = plan.issues.where((i) => i.code == 'ALLERGY_CONFLICT').toList();
    final others = plan.issues.where((i) => i.code != 'ALLERGY_CONFLICT').toList();
    final warnings = showWarnings ? plan.aiWarnings.where((w) => !w.contains('_TRUNCATED')).toList() : <String>[];
    if (allergies.isEmpty && others.isEmpty && warnings.isEmpty) return const SizedBox.shrink();

    Widget row(PlanIssue i, IconData icon, Color color) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
              Expanded(child: Text(issueText(context, i, plan.meals), style: text.bodyMedium?.copyWith(color: color))),
            ],
          ),
        );

    // Short summary of the minor flags, e.g. "28 foods without an amount · 7 meals without a time".
    final noAmount = others.where((i) => i.code == 'MISSING_QUANTITY').length;
    final noTime = others.where((i) => i.code == 'MISSING_TIME').length;
    final rest = others.length - noAmount - noTime;
    final summary = [
      if (noAmount > 0) t.issuesNoAmount(noAmount),
      if (noTime > 0) t.issuesNoTime(noTime),
      if (rest > 0) t.issuesOther(rest),
    ].join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Allergy conflicts matter for safety: always open, in red.
        if (allergies.isNotEmpty)
          Card(
            key: const Key('planAllergies'),
            color: scheme.errorContainer,
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.issuesTitle, style: text.titleSmall?.copyWith(color: scheme.onErrorContainer)),
                  const SizedBox(height: 8),
                  for (final i in allergies) row(i, Icons.warning_amber_rounded, scheme.onErrorContainer),
                ],
              ),
            ),
          ),
        // Everything else is a check-with-your-dietitian note: one quiet row that opens on tap.
        if (others.isNotEmpty)
          Card(
            key: const Key('planIssues'),
            margin: const EdgeInsets.only(bottom: 12),
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              key: const Key('planIssuesTile'),
              shape: const Border(),
              collapsedShape: const Border(),
              leading: Icon(Icons.fact_check_outlined, color: scheme.tertiary),
              title: Text(t.issuesCount(others.length), style: text.titleSmall),
              subtitle: summary.isEmpty ? null : Text(summary, style: text.bodySmall),
              childrenPadding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 16),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final i in others) row(i, Icons.info_outline, scheme.onSurfaceVariant),
                const SizedBox(height: 4),
                Text(t.issuesNote, style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
        if (warnings.isNotEmpty)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.aiWarningsTitle, style: text.titleSmall),
                  const SizedBox(height: 8),
                  for (final w in warnings) Text('• $w', style: text.bodyMedium),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Read-only meal card used in plan details and the daily schedule.
class MealCard extends StatelessWidget {
  const MealCard({super.key, required this.meal, this.trailing, this.subtitle, this.footer});
  final PlanMeal meal;
  final Widget? trailing;
  final Widget? subtitle;

  /// Below the meal (e.g. today's actions).
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final v = meal.shown;
    final est = meal.usesEstimate;
    final macros = [
      if (v.calories != null) '${est ? '~' : ''}${t.kcalValue(fmtNum(context, v.calories))}',
      if (v.proteinG != null) '${t.protein} ${t.gramsValue(fmtNum(context, v.proteinG))}',
      if (v.carbsG != null) '${t.carbs} ${t.gramsValue(fmtNum(context, v.carbsG))}',
      if (v.fatG != null) '${t.fat} ${t.gramsValue(fmtNum(context, v.fatG))}',
      if (est) t.aiEstimateTag,
    ];
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: context.softAccent, borderRadius: BorderRadius.circular(12)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.schedule_rounded, size: 16, color: AppColors.accent),
                      const SizedBox(width: 4),
                      Text(fmtTime(context, meal.effectiveTime),
                          style: text.labelLarge?.copyWith(color: AppColors.accent, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(meal.name, style: text.titleMedium)),
                ?trailing,
              ],
            ),
            ?subtitle,
            if (meal.items.isNotEmpty) const SizedBox(height: 10),
            for (final i in meal.items)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: const EdgeInsetsDirectional.only(top: 7, end: 10),
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(color: AppColors.green300, shape: BoxShape.circle),
                    ),
                    Expanded(
                      child: Text(
                        [
                          i.name,
                          if (i.quantity != null) '${fmtNum(context, i.quantity)}${i.unit != null ? ' ${i.unit}' : ''}',
                          if (i.notes != null) '(${i.notes})',
                        ].join(' '),
                        style: text.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            if (meal.instructions != null) ...[
              const SizedBox(height: 6),
              Text(meal.instructions!, style: text.bodySmall?.copyWith(color: context.muted)),
            ],
            if (macros.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final m in macros)
                    Container(
                      key: m == t.aiEstimateTag ? Key('estimateTag_${meal.id}') : null,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: m == t.aiEstimateTag ? context.softAccent : context.softSurface,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(m, style: text.labelMedium),
                    ),
                ],
              ),
            ],
            ?footer,
          ],
        ),
      ),
    );
  }
}

/// Totals row: what the plan states vs. the sum of its meals (never merged or adjusted).
class PlanTotals extends StatelessWidget {
  const PlanTotals({super.key, required this.plan, this.meals});
  final NutritionPlan plan;

  /// Meals to sum (one day of a multi-day plan). Defaults to all meals.
  final List<PlanMeal>? meals;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final list = meals ?? plan.meals;
    final sum = MacroTotals.sumOf(list);
    final estimated = list.any((m) => m.usesEstimate) ? MacroTotals.shownSumOf(list) : null;
    Widget row(String label, MacroTotals m) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            '$label: ${t.kcalValue(fmtNum(context, m.calories))} · ${t.protein} ${fmtNum(context, m.proteinG)} · '
            '${t.carbs} ${fmtNum(context, m.carbsG)} · ${t.fat} ${fmtNum(context, m.fatG)}',
            style: text.bodyMedium,
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (plan.dailyTotals != null && !plan.dailyTotals!.isEmpty) row(t.dailyTotalsStated, plan.dailyTotals!),
        if (!sum.isEmpty) row(t.mealsTotal, sum),
        if (estimated != null && !estimated.isEmpty) row(t.mealsTotalEstimated, estimated),
      ],
    );
  }
}
