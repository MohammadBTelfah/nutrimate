import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/validation/validators.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/form_widgets.dart';
import '../../../shared/widgets/ui.dart';
import '../../body_composition/presentation/body_widgets.dart';
import '../../tracking/domain/tracking.dart';
import '../../tracking/presentation/tracking_providers.dart';
import '../data/measurements_repository.dart';
import '../../../app/app_shell.dart';
import '../domain/measurement.dart';

typedef SeriesQuery = ({String metric, int? days});

final seriesProvider = FutureProvider.autoDispose.family<Series, SeriesQuery>((ref, q) {
  final now = ref.watch(clockProvider)();
  final from = q.days == null ? null : localDay(DateTime(now.year, now.month, now.day).subtract(Duration(days: q.days! - 1)));
  return ref.watch(measurementsRepositoryProvider).series(q.metric, from);
});

String sourceLabel(AppLocalizations t, String s) => switch (s) {
      'home' => t.srcHome,
      'clinic' => t.srcClinic,
      'gym' => t.srcGym,
      'body-report' => t.srcReport,
      _ => t.srcOther,
    };

/// Weight and body measurements over time, from the user's entries and reports.
class ProgressScreen extends ConsumerStatefulWidget {
  const ProgressScreen({super.key});

  @override
  ConsumerState<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends ConsumerState<ProgressScreen> {
  String _metric = 'weight';
  int? _days = 30;

  SeriesQuery get _q => (metric: _metric, days: _days);

  Future<void> _add() async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => AddMeasurementDialog(initialType: metricDef(_metric).entry ? _metric : 'weight'),
    );
    if (saved == true) {
      ref.invalidate(seriesProvider);
      ref.invalidate(dashboardProvider);
    }
  }

  Future<void> _delete(SeriesPoint p) async {
    final t = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(t.deleteEntryConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t.cancel)),
          TextButton(key: const Key('confirmDelete'), onPressed: () => Navigator.pop(ctx, true), child: Text(t.delete)),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(measurementsRepositoryProvider).delete(p.id);
      ref.invalidate(seriesProvider);
      ref.invalidate(dashboardProvider);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failureMessage(t, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final series = ref.watch(seriesProvider(_q));
    final df = DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag());

    return Scaffold(
      appBar: AppBar(leading: const ShellLeading(), title: Text(t.progressTitle), actions: const [LanguageToggle()]),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('addMeasurement'),
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: Text(t.addEntry),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 96),
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final m in progressMetrics)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        key: Key('metric_${m.key}'),
                        label: Text(metricName(t, m.key)),
                        selected: _metric == m.key,
                        onSelected: (_) => setState(() => _metric = m.key),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<int?>(
              key: const Key('range'),
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: 7, label: Text(t.days7)),
                ButtonSegment(value: 30, label: Text(t.days30)),
                ButtonSegment(value: 90, label: Text(t.days90)),
                ButtonSegment(value: null, label: Text(t.allTime)),
              ],
              selected: {_days},
              onSelectionChanged: (s) => setState(() => _days = s.first),
            ),
            gap16,
            switch (series) {
              AsyncValue(value: final s?) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (s.progress case final p?) Entrance(index: 0, child: _ProgressCard(p: p)),
                    if (s.points.isEmpty)
                      EmptyState(
                        icon: metricDef(s.metric).entry ? Icons.straighten_rounded : Icons.description_rounded,
                        message: Text(
                          metricDef(s.metric).entry ? t.noEntriesYet : t.reportOnlyMetric,
                          key: const Key('noPoints'),
                        ),
                      )
                    else ...[
                      Entrance(
                        index: 1,
                        child: AppCard(padding: const EdgeInsetsDirectional.fromSTEB(8, 20, 16, 8), child: _SeriesChart(series: s)),
                      ),
                      SectionTitle(t.entries),
                      for (final p in s.points.reversed)
                        ListTile(
                          leading: IconBadge(
                            p.fromReport ? Icons.description_rounded : Icons.straighten_rounded,
                            tint: p.fromReport ? context.muted : AppColors.accent,
                            size: 16,
                          ),
                          key: Key('point_${p.id}'),
                          contentPadding: EdgeInsets.zero,
                          title: Text(fmtValue(context, p.value, s.unit)),
                          subtitle: Text([df.format(p.date), sourceLabel(t, p.source), ?p.note].join(' · ')),
                          trailing: p.fromReport
                              ? const Icon(Icons.description_outlined)
                              : IconButton(
                                  key: Key('deletePoint_${p.id}'),
                                  tooltip: t.delete,
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () => _delete(p),
                                ),
                          onTap: p.fromReport ? () => context.push('/body/${p.id}') : null,
                        ),
                    ],
                  ],
                ),
              AsyncValue(:final error?) => Column(
                  children: [
                    Text(failureMessage(t, error)),
                    TextButton(onPressed: () => ref.invalidate(seriesProvider(_q)), child: Text(t.retry)),
                  ],
                ),
              _ => const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
            },
          ],
        ),
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.p});
  final WeightProgress p;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    String kg(double v) => fmtValue(context, v, 'kg');
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: GradientHero(
        key: const Key('progressCard'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const IconBadge(Icons.flag_rounded, onDark: true),
                const SizedBox(width: 12),
                Expanded(child: Text(t.towardTarget, style: text.titleMedium?.copyWith(color: AppColors.cream50))),
                if (p.percent != null)
                  CountUp(
                    value: p.percent!.toDouble(),
                    format: (v) => '${v.round()}%',
                    style: text.headlineSmall?.copyWith(color: AppColors.accent100),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(t.progressLine(kg(p.start), kg(p.current), kg(p.target)), style: text.bodyMedium?.copyWith(color: AppColors.cream200)),
            const SizedBox(height: 10),
            if (p.percent != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: (p.percent! / 100).clamp(0, 1).toDouble()),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, _) => LinearProgressIndicator(
                    value: v,
                    minHeight: 10,
                    color: AppColors.accent,
                    backgroundColor: AppColors.cream50.withValues(alpha: 0.15),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            Text(
              p.toGoKg.abs() < 0.05
                  ? t.targetReached
                  : (p.percent != null && p.percent! < 0)
                      ? t.awayFromTarget(kg(p.toGoKg.abs()))
                      : t.toGo(kg(p.toGoKg.abs()), p.percent ?? 0),
              key: const Key('progressText'),
              style: text.bodyMedium?.copyWith(color: AppColors.cream50, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _SeriesChart extends StatelessWidget {
  const _SeriesChart({required this.series});
  final Series series;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final pts = series.points;
    final first = pts.first.date;
    double x(DateTime d) => d.difference(first).inDays.toDouble();
    final values = [for (final p in pts) p.value, ?series.target];
    final lo = values.reduce((a, b) => a < b ? a : b), hi = values.reduce((a, b) => a > b ? a : b);
    final pad = hi == lo ? (hi.abs() * 0.05 + 1) : (hi - lo) * 0.15;
    final maxX = x(pts.last.date);
    final df = DateFormat.Md(Localizations.localeOf(context).toLanguageTag());

    return SizedBox(
      height: 220,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: LineChart(
          key: const Key('seriesChart'),
          LineChartData(
            minX: 0,
            maxX: maxX == 0 ? 1 : maxX,
            minY: lo - pad,
            maxY: hi + pad,
            gridData: const FlGridData(drawVerticalLine: false),
            borderData: FlBorderData(show: false),
            extraLinesData: series.target == null
                ? null
                : ExtraLinesData(horizontalLines: [
                    HorizontalLine(
                      y: series.target!,
                      color: scheme.tertiary,
                      dashArray: [6, 4],
                      label: HorizontalLineLabel(show: true, labelResolver: (_) => t.targetWeight),
                    ),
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
                  interval: maxX == 0 ? 1 : maxX,
                  getTitlesWidget: (v, meta) => SideTitleWidget(
                    meta: meta,
                    child: Text(df.format(first.add(Duration(days: v.round()))), style: Theme.of(context).textTheme.labelSmall),
                  ),
                ),
              ),
            ),
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (_) => scheme.secondaryContainer,
                getTooltipItems: (spots) => [
                  for (final s in spots)
                    LineTooltipItem(
                      '${fmtValue(context, s.y, series.unit)}\n${fmtVisitDate(context, pts[s.spotIndex].date)}\n${sourceLabel(t, pts[s.spotIndex].source)}',
                      TextStyle(color: scheme.onSecondaryContainer, fontWeight: FontWeight.w600),
                    ),
                ],
              ),
            ),
            lineBarsData: [
              LineChartBarData(
                spots: [for (final p in pts) FlSpot(x(p.date), p.value)],
                color: scheme.primary,
                barWidth: 3,
                dotData: FlDotData(
                  getDotPainter: (spot, _, _, i) => FlDotCirclePainter(
                    radius: 4,
                    color: pts[i].fromReport ? scheme.tertiary : scheme.primary,
                    strokeWidth: 0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AddMeasurementDialog extends ConsumerStatefulWidget {
  const AddMeasurementDialog({super.key, required this.initialType});
  final String initialType;

  @override
  ConsumerState<AddMeasurementDialog> createState() => _AddMeasurementDialogState();
}

class _AddMeasurementDialogState extends ConsumerState<AddMeasurementDialog> {
  final _form = GlobalKey<FormState>();
  final _value = TextEditingController();
  final _note = TextEditingController();
  late String _type = widget.initialType;
  late String _unit = metricDef(widget.initialType).inputUnits.first;
  late DateTime _date = ref.read(clockProvider)();
  String _source = 'home';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _value.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = AppLocalizations.of(context);
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(measurementsRepositoryProvider).create(NewMeasurement(
            type: _type,
            value: parseNumber(_value.text)!,
            unit: _unit,
            date: localDay(_date),
            source: _source,
            note: _note.text.trim().isEmpty ? null : _note.text.trim(),
          ));
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() => _error = failureMessage(t, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final def = metricDef(_type);
    final (lo, hi) = rangeIn(def, _unit);
    String unitLabel(String u) => switch (u) {
          'kg' => t.unitKg,
          'lb' => t.unitLb,
          'cm' => t.unitCm,
          'in' => t.unitIn,
          _ => u,
        };
    return AlertDialog(
      title: Text(t.addEntry),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              key: const Key('entryType'),
              initialValue: _type,
              isExpanded: true,
              decoration: InputDecoration(labelText: t.metricLabel),
              items: [
                for (final m in progressMetrics.where((m) => m.entry))
                  DropdownMenuItem(value: m.key, child: Text(metricName(t, m.key))),
              ],
              onChanged: (v) => setState(() {
                _type = v!;
                _unit = metricDef(v).inputUnits.first;
              }),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    key: const Key('entryValue'),
                    controller: _value,
                    autofocus: true,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: t.valueLabel),
                    validator: Validators(t).numberIn(double.parse(lo.toStringAsFixed(1)), double.parse(hi.toStringAsFixed(1))),
                  ),
                ),
                if (def.inputUnits.length > 1) ...[
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 104,
                    child: DropdownButtonFormField<String>(
                      key: const Key('entryUnit'),
                      initialValue: _unit,
                      isExpanded: true,
                      decoration: const InputDecoration(contentPadding: EdgeInsetsDirectional.fromSTEB(12, 14, 4, 14)),
                      items: [for (final u in def.inputUnits) DropdownMenuItem(value: u, child: Text(unitLabel(u)))],
                      onChanged: (u) => setState(() => _unit = u!),
                    ),
                  ),
                ] else
                  Padding(padding: const EdgeInsets.only(top: 20, left: 8, right: 8), child: Text(unitLabel(_unit))),
              ],
            ),
            ListTile(
              key: const Key('entryDate'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event),
              title: Text(fmtVisitDate(context, _date)),
              onTap: () async {
                final now = ref.read(clockProvider)();
                final d = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: now.subtract(const Duration(days: 730)),
                  lastDate: now,
                );
                if (d != null) setState(() => _date = d);
              },
            ),
            DropdownButtonFormField<String>(
              key: const Key('entrySource'),
              initialValue: _source,
              decoration: InputDecoration(labelText: t.measuredAt),
              items: [for (final s in measurementSources) DropdownMenuItem(value: s, child: Text(sourceLabel(t, s)))],
              onChanged: (s) => setState(() => _source = s!),
            ),
            TextFormField(
              key: const Key('entryNote'),
              controller: _note,
              maxLength: 500,
              decoration: InputDecoration(labelText: t.noteOptional),
            ),
            FormError(_error),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancel)),
        SubmitButton(key: const Key('saveEntry'), label: t.save, busy: _busy, onPressed: _save),
      ],
    );
  }
}
