import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_failure.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/form_widgets.dart';
import '../../../shared/widgets/ui.dart';
import '../domain/nutrition_plan.dart';
import 'plan_widgets.dart';
import 'plans_providers.dart';

/// Side-by-side view of two confirmed plans: daily totals and meals.
class CompareScreen extends ConsumerStatefulWidget {
  const CompareScreen({super.key});

  @override
  ConsumerState<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends ConsumerState<CompareScreen> {
  String? _a, _b;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final list = ref.watch(plansListProvider);
    final df = DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag());

    return Scaffold(
      appBar: AppBar(title: Text(t.compareTitle), actions: const [LanguageToggle()]),
      body: SafeArea(
        child: list.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text(failureMessage(t, e))),
          data: (all) {
            final confirmed = all.where((p) => p.status == PlanStatus.confirmed).toList();
            if (confirmed.length < 2) {
              return ListView(
                padding: const EdgeInsets.all(24),
                children: [EmptyState(icon: Icons.compare_arrows_rounded, message: Text(t.needTwoPlans, key: const Key('needTwoPlans')))],
              );
            }
            _a ??= confirmed[0].id;
            _b ??= confirmed[1].id;
            DropdownButtonFormField<String> pick(Key key, String label, String value, ValueChanged<String?> on) =>
                DropdownButtonFormField<String>(
                  key: key,
                  initialValue: value,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: label),
                  items: [
                    for (final p in confirmed)
                      DropdownMenuItem(
                        value: p.id,
                        child: Text('${planTitle(t, p.title)} · ${df.format(p.createdAt.toLocal())}',
                            overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: on,
                );
            return ListView(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 32),
              children: [
                pick(const Key('comparePickA'), t.planA, _a!, (v) => setState(() => _a = v)),
                gap16,
                pick(const Key('comparePickB'), t.planB, _b!, (v) => setState(() => _b = v)),
                gap16,
                _Comparison(aId: _a!, bId: _b!),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Comparison extends ConsumerWidget {
  const _Comparison({required this.aId, required this.bId});
  final String aId, bId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppLocalizations.of(context);
    final a = ref.watch(planProvider(aId)).value;
    final b = ref.watch(planProvider(bId)).value;
    if (a == null || b == null) return const Center(child: CircularProgressIndicator());

    // Prefer the totals written in the plan; fall back to the sum of meals.
    MacroTotals totals(NutritionPlan p) {
      final s = MacroTotals.sumOf(p.mealsForDay(1));
      final d = p.dailyTotals;
      return MacroTotals(
        calories: d?.calories ?? s.calories,
        proteinG: d?.proteinG ?? s.proteinG,
        carbsG: d?.carbsG ?? s.carbsG,
        fatG: d?.fatG ?? s.fatG,
      );
    }

    final ta = totals(a), tb = totals(b);
    String diff(double? x, double? y) {
      if (x == null || y == null) return t.notStated;
      final d = y - x;
      return '${d > 0 ? '+' : ''}${fmtNum(context, d)}';
    }

    TableRow row(String label, double? x, double? y, {bool header = false}) {
      final style = header ? Theme.of(context).textTheme.labelLarge : null;
      Widget cell(String s) => Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12), child: Text(s, style: style));
      return TableRow(children: [
        cell(label),
        cell(fmtNum(context, x)),
        cell(fmtNum(context, y)),
        cell(diff(x, y)),
      ]);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (a.cycleDays > 1 || b.cycleDays > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(t.compareDayNote, key: const Key('compareDayNote'), style: Theme.of(context).textTheme.bodySmall),
          ),
        AppCard(
          padding: const EdgeInsets.all(8),
          child: Table(
          key: const Key('compareTable'),
          border: const TableBorder(horizontalInside: BorderSide(color: AppColors.cream200)),
          columnWidths: const {0: FlexColumnWidth(1.4)},
          children: [
            TableRow(
              decoration: BoxDecoration(color: context.softAccent, borderRadius: BorderRadius.circular(12)),
              children: [
              for (final h in ['', t.planA, t.planB, t.difference])
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                  child: Text(h, style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
                ),
            ]),
            row(t.calories, ta.calories, tb.calories),
            row(t.protein, ta.proteinG, tb.proteinG),
            row(t.carbs, ta.carbsG, tb.carbsG),
            row(t.fat, ta.fatG, tb.fatG),
            row(t.mealsLabel, a.mealsForDay(1).length.toDouble(), b.mealsForDay(1).length.toDouble()),
          ],
        )),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final p in [a, b])
              Expanded(
                child: AppCard(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(planTitle(t, p.title), style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 8),
                      for (final m in p.scheduleFor(1))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            '${fmtTime(context, m.time)} · ${m.name}\n${m.items.map((i) => i.name).join(' · ')}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
