import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/validation/validators.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/form_widgets.dart';
import '../../../shared/widgets/ui.dart';
import '../data/tracking_repository.dart';
import '../domain/tracking.dart';
import '../../../app/app_shell.dart';
import 'tracking_providers.dart';

final waterHistoryProvider = FutureProvider.autoDispose.family<WaterHistory, int>((ref, days) {
  final now = ref.watch(clockProvider)();
  final today = DateTime(now.year, now.month, now.day);
  return ref
      .watch(trackingRepositoryProvider)
      .waterHistory(localDay(today.subtract(Duration(days: days - 1))), localDay(today));
});

class WaterScreen extends ConsumerStatefulWidget {
  const WaterScreen({super.key});

  @override
  ConsumerState<WaterScreen> createState() => _WaterScreenState();
}

class _WaterScreenState extends ConsumerState<WaterScreen> {
  int _range = 7;
  bool _busy = false;

  Future<void> _run(Future<void> Function(TrackingRepository repo) f) async {
    final t = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      await f(ref.read(trackingRepositoryProvider));
      final date = ref.read(todayProvider);
      invalidateDay(ref, date);
      ref.invalidate(waterHistoryProvider);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failureMessage(t, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<int?> _askMl(String title, {int? initial, int min = 1, int max = 5000, bool allowClear = false}) {
    final t = AppLocalizations.of(context);
    final c = TextEditingController(text: initial?.toString());
    final form = GlobalKey<FormState>();
    return showDialog<int?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Form(
          key: form,
          child: TextFormField(
            key: const Key('mlField'),
            controller: c,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(suffixText: t.unitMl),
            validator: (v) {
              final err = Validators(t).numberIn(min, max)(v);
              if (err != null) return err;
              return parseNumber(v)! != parseNumber(v)!.roundToDouble() ? t.errInvalidNumber : null;
            },
          ),
        ),
        actions: [
          if (allowClear)
            TextButton(key: const Key('clearGoal'), onPressed: () => Navigator.pop(ctx, -1), child: Text(t.clearGoal)),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t.cancel)),
          FilledButton(
            key: const Key('mlOk'),
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(ctx, parseNumber(c.text)!.toInt());
            },
            child: Text(t.save),
          ),
        ],
      ),
    );
  }

  Future<void> _add(int ml) => _run((repo) => repo.addWater(ref.read(todayProvider), ml));

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final date = ref.watch(todayProvider);
    final day = ref.watch(waterDayProvider(date));
    final nf = NumberFormat.decimalPattern(Localizations.localeOf(context).toLanguageTag());
    final tf = DateFormat.Hm(Localizations.localeOf(context).toLanguageTag());

    return Scaffold(
      appBar: AppBar(leading: const ShellLeading(), title: Text(t.waterTitle), actions: const [LanguageToggle()]),
      body: SafeArea(
        child: day.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(failureMessage(t, e)),
              gap16,
              OutlinedButton(onPressed: () => ref.invalidate(waterDayProvider(date)), child: Text(t.retry)),
            ],
          ),
          data: (w) => ListView(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 32),
            children: [
              Entrance(
                index: 0,
                child: GradientHero(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const IconBadge(Icons.water_drop_rounded, onDark: true, size: 26),
                          const SizedBox(width: 16),
                          Expanded(
                            child: CountUp(
                              key: const Key('waterTotal'),
                              value: w.totalMl.toDouble(),
                              format: (v) => t.mlValue(nf.format(v.round())),
                              style: text.displaySmall?.copyWith(color: AppColors.cream50, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              w.goalMl == null
                                  ? t.noWaterGoal
                                  : w.goalIsAuto
                                      ? t.waterGoalAuto(nf.format(w.goalMl))
                                      : t.waterGoalOf(nf.format(w.goalMl)),
                              key: const Key('waterGoalText'),
                              style: text.bodyMedium?.copyWith(color: AppColors.cream200),
                            ),
                          ),
                          TextButton(
                            key: const Key('setGoal'),
                            style: TextButton.styleFrom(foregroundColor: AppColors.accent100),
                    onPressed: _busy
                        ? null
                        : () async {
                            final v = await _askMl(t.setWaterGoal, initial: w.goalMl, min: 250, max: 10000, allowClear: w.goalMl != null && !w.goalIsAuto);
                            if (v != null) await _run((repo) => repo.setWaterGoal(v == -1 ? null : v));
                          },
                            child: Text(w.goalMl == null || w.goalIsAuto ? t.setWaterGoal : t.changeGoal),
                          ),
                        ],
                      ),
                      if (w.goalMl != null) ...[
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: (w.totalMl / w.goalMl!).clamp(0, 1).toDouble()),
                            duration: const Duration(milliseconds: 800),
                            curve: Curves.easeOutCubic,
                            builder: (_, v, _) => LinearProgressIndicator(
                              value: v,
                              minHeight: 10,
                              color: AppColors.accent,
                              backgroundColor: AppColors.cream50.withValues(alpha: 0.15),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              gap16,
              Entrance(
                index: 1,
                child: Row(
                  children: [
                    for (final ml in const [100, 250, 500]) ...[
                      Expanded(
                        child: Card(
                          key: Key('add$ml'),
                          child: InkWell(
                            onTap: _busy ? null : () => _add(ml),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: Column(
                                children: [
                                  SizedBox(height: 28, child: Center(child: Icon(Icons.water_drop_rounded, color: const Color(0xFF2E7DAF), size: 16.0 + ml / 50))),
                                  const SizedBox(height: 6),
                                  Text('+ ${t.mlValue(nf.format(ml))}', style: text.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Card(
                        key: const Key('addCustomWater'),
                        color: context.softAccent,
                        child: InkWell(
                          onTap: _busy
                              ? null
                              : () async {
                                  final v = await _askMl(t.customAmount);
                                  if (v != null) await _add(v);
                                },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
                            child: Column(
                              children: [
                                const SizedBox(height: 28, child: Center(child: Icon(Icons.add_rounded, color: AppColors.accent, size: 26))),
                                const SizedBox(height: 6),
                                Text(t.customAmount, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.labelLarge),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (w.entries.isNotEmpty) ...[
                SectionTitle(t.todayEntries),
                for (final e in w.entries.reversed)
                  ListTile(
                    leadingAndTrailingTextStyle: text.bodyMedium,
                    key: Key('water_${e.id}'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const IconBadge(Icons.water_drop_rounded, tint: Color(0xFF2E7DAF), size: 16),
                    title: Text(t.mlValue(nf.format(e.ml))),
                    subtitle: e.at == null ? null : Text(tf.format(e.at!)),
                    trailing: IconButton(
                      key: Key('deleteWater_${e.id}'),
                      tooltip: t.delete,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: _busy ? null : () => _run((repo) => repo.deleteWater(e.id)),
                    ),
                  ),
              ],
              const SizedBox(height: 8),
              SectionTitle(t.history),
              Row(
                children: [
                  Expanded(child: SegmentedButton<int>(
                    key: const Key('waterRange'),
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: 7, label: Text(t.days7)),
                      ButtonSegment(value: 30, label: Text(t.days30)),
                      ButtonSegment(value: 90, label: Text(t.days90)),
                    ],
                    selected: {_range},
                    onSelectionChanged: (s) => setState(() => _range = s.first),
                  )),
                ],
              ),
              gap16,
              AppCard(padding: const EdgeInsetsDirectional.fromSTEB(8, 20, 16, 8), child: _WaterChart(days: _range)),
            ],
          ),
        ),
      ),
    );
  }
}

class _WaterChart extends ConsumerWidget {
  const _WaterChart({required this.days});
  final int days;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final df = DateFormat.Md(Localizations.localeOf(context).toLanguageTag());
    final nf = NumberFormat.decimalPattern(Localizations.localeOf(context).toLanguageTag());
    return ref.watch(waterHistoryProvider(days)).when(
          loading: () => const SizedBox(height: 180, child: Center(child: CircularProgressIndicator())),
          error: (e, _) => Text(failureMessage(t, e)),
          data: (h) {
            final every = (h.days.length / 6).ceil();
            return SizedBox(
              height: 180,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: BarChart(
                  key: const Key('waterChart'),
                  BarChartData(
                    gridData: const FlGridData(drawVerticalLine: false),
                    borderData: FlBorderData(show: false),
                    // Room above the higher of the goal and the best day, so the goal line is always on the chart.
                    maxY: h.goalMl == null
                        ? null
                        : ([h.goalMl!, ...h.days.map((d) => d.$2)].reduce((a, b) => a > b ? a : b) * 1.15).ceilToDouble(),
                    extraLinesData: h.goalMl == null
                        ? null
                        : ExtraLinesData(horizontalLines: [
                            HorizontalLine(y: h.goalMl!.toDouble(), color: scheme.tertiary, dashArray: [6, 4]),
                          ]),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(),
                      rightTitles: const AxisTitles(),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 44,
                          getTitlesWidget: (v, meta) => SideTitleWidget(
                            meta: meta,
                            child: Text(meta.formattedValue, style: Theme.of(context).textTheme.labelSmall),
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          getTitlesWidget: (v, meta) {
                            final i = v.toInt();
                            if (i % every != 0 && i != h.days.length - 1) return const SizedBox.shrink();
                            return SideTitleWidget(
                              meta: meta,
                              child: Text(df.format(DateTime.parse(h.days[i].$1)), style: Theme.of(context).textTheme.labelSmall),
                            );
                          },
                        ),
                      ),
                    ),
                    barTouchData: BarTouchData(
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) => scheme.secondaryContainer,
                        getTooltipItem: (group, _, rod, _) => BarTooltipItem(
                          '${df.format(DateTime.parse(h.days[group.x].$1))}\n${t.mlValue(nf.format(rod.toY))}',
                          TextStyle(color: scheme.onSecondaryContainer, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    barGroups: [
                      for (var i = 0; i < h.days.length; i++)
                        BarChartGroupData(x: i, barRods: [
                          BarChartRodData(
                            toY: h.days[i].$2.toDouble(),
                            color: scheme.primary,
                            width: days <= 7 ? 16 : (days <= 30 ? 6 : 2),
                          ),
                        ]),
                    ],
                  ),
                ),
              ),
            );
          },
        );
  }
}
