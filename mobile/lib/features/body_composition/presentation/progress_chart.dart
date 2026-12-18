import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../domain/body_report.dart';
import 'body_widgets.dart';

/// Interactive line chart of one metric across confirmed visits (oldest → newest).
class ProgressChart extends StatefulWidget {
  const ProgressChart({super.key, required this.visits});

  /// Confirmed visits in chronological order.
  final List<BodyReport> visits;

  @override
  State<ProgressChart> createState() => _ProgressChartState();
}

class _ProgressChartState extends State<ProgressChart> {
  String? _metric;

  /// Known metrics recorded in at least two visits.
  List<MetricSpec> get _available => [
        for (final s in metricSpecs)
          if (s.group == MetricGroup.main && widget.visits.where((v) => v.metric(s.key) != null).length >= 2) s,
      ];

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final available = _available;
    if (available.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(t.chartNeedsTwo, key: const Key('chartEmpty')),
      );
    }
    final spec = available.firstWhere((s) => s.key == _metric, orElse: () => available.first);
    final points = [
      for (final v in widget.visits)
        if (v.metric(spec.key) case final m?) (date: v.visitDate!, value: m.value),
    ];
    final df = DateFormat.Md(Localizations.localeOf(context).toLanguageTag());
    final values = points.map((p) => p.value);
    final lo = values.reduce((a, b) => a < b ? a : b), hi = values.reduce((a, b) => a > b ? a : b);
    final pad = hi == lo ? (hi.abs() * 0.05 + 1) : (hi - lo) * 0.15;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final s in available)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    key: Key('chart_${s.key}'),
                    label: Text(metricName(t, s.key)),
                    selected: s.key == spec.key,
                    onSelected: (_) => setState(() => _metric = s.key),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 200,
          // Time runs left→right in both languages.
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: LineChart(
              key: const Key('progressChart'),
              LineChartData(
                minY: lo - pad,
                maxY: hi + pad,
                gridData: const FlGridData(drawVerticalLine: false),
                borderData: FlBorderData(show: false),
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
                      interval: 1,
                      getTitlesWidget: (v, meta) {
                        final i = v.round();
                        if (i != v || i < 0 || i >= points.length) return const SizedBox.shrink();
                        return SideTitleWidget(
                          meta: meta,
                          child: Text(df.format(points[i].date), style: Theme.of(context).textTheme.labelSmall),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => scheme.secondaryContainer,
                    getTooltipItems: (spots) => [
                      for (final s in spots)
                        LineTooltipItem(
                          '${fmtValue(context, s.y, spec.unit)}\n${fmtVisitDate(context, points[s.x.round()].date)}',
                          TextStyle(color: scheme.onSecondaryContainer, fontWeight: FontWeight.w600),
                        ),
                    ],
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: [for (var i = 0; i < points.length; i++) FlSpot(i.toDouble(), points[i].value)],
                    color: scheme.primary,
                    barWidth: 3,
                    dotData: const FlDotData(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
