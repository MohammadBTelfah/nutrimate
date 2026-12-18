import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/form_widgets.dart';
import '../../../shared/widgets/ui.dart';
import '../../nutrition_plans/presentation/plan_widgets.dart';
import '../../tracking/domain/tracking.dart';
import '../../tracking/presentation/tracking_providers.dart';
import '../data/assistant_repository.dart';
import '../domain/assistant.dart';

/// Last 7 days from the user's records, put into words by the AI on request.
class WeeklyScreen extends ConsumerStatefulWidget {
  const WeeklyScreen({super.key});

  @override
  ConsumerState<WeeklyScreen> createState() => _WeeklyScreenState();
}

class _WeeklyScreenState extends ConsumerState<WeeklyScreen> {
  WeeklyInsight? _result;
  bool _busy = false;
  String? _error;

  Future<void> _make() async {
    final t = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode == 'ar' ? 'ar' : 'en';
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await ref.read(assistantRepositoryProvider).insights(to: localDay(ref.read(clockProvider)()), lang: lang);
      if (mounted) setState(() => _result = r);
    } catch (e) {
      if (mounted) setState(() => _error = failureMessage(t, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final r = _result;
    return Scaffold(
      appBar: AppBar(title: Text(t.weeklyTitle), actions: const [LanguageToggle()]),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(t.weeklyIntro, style: text.bodyMedium),
            const SizedBox(height: 12),
            SubmitButton(key: const Key('makeSummary'), label: t.makeSummary, busy: _busy, onPressed: _make),
            FormError(_error),
            if (r != null) ...[
              const SizedBox(height: 16),
              if (r.summary == null)
                Text(t.noWeekRecords, key: const Key('noWeekRecords'), style: text.bodyLarge)
              else
                _SummaryCard(summary: r.summary!),
              SectionTitle(t.weekNumbers),
              _StatsCard(stats: r.stats),
            ],
          ],
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.summary});
  final WeeklySummary summary;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    Widget list(String title, List<String> items, IconData icon) => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              for (final s in items)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(icon, size: 18, color: context.muted),
                    const SizedBox(width: 8),
                    Expanded(child: Text(s)),
                  ]),
                ),
            ],
          ),
        );
    return AppCard(
      key: const Key('weeklySummary'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(summary.headline, style: text.titleMedium),
          if (summary.wins.isNotEmpty) list(t.winsTitle, summary.wins, Icons.check_circle_outline),
          if (summary.focus.isNotEmpty) list(t.focusTitle, summary.focus, Icons.flag_outlined),
          if (summary.tip != null) list(t.tipTitle, [summary.tip!], Icons.lightbulb_outline),
          const SizedBox(height: 12),
          Text(t.aiWrittenNote, style: text.bodySmall?.copyWith(color: context.muted)),
        ],
      ),
    );
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.stats});
  final WeeklyStats stats;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final s = stats;
    final rows = <(String, String)>[
      (t.weekRange, '${s.from} – ${s.to}'),
      if (s.plannedMeals > 0) (t.statPlannedEaten, t.statOf(s.eatenPlanned, s.plannedMeals)),
      if (s.plannedMeals > 0) (t.statSkipped, '${s.skippedPlanned}'),
      (t.statExtra, '${s.extraMeals}'),
      (t.statAvgKcal, s.avgCaloriesRecorded == null ? '—' : t.kcalValue(fmtNum(context, s.avgCaloriesRecorded))),
      if (s.waterGoalMl != null) (t.statWaterDays, t.statOf(s.waterGoalDays, 7)),
      if (s.weightStart != null)
        (t.statWeight, s.weightEnd == null ? '${fmtNum(context, s.weightStart)} kg' : '${fmtNum(context, s.weightStart)} → ${fmtNum(context, s.weightEnd)} kg'),
    ];
    return AppCard(
      key: const Key('weeklyStats'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Expanded(child: Text(label, style: text.bodyMedium)),
                Text(value, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              ]),
            ),
          if (s.itemsWithoutCalories > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(t.statMissingKcal(s.itemsWithoutCalories), style: text.bodySmall?.copyWith(color: AppColors.accent)),
            ),
        ],
      ),
    );
  }
}
