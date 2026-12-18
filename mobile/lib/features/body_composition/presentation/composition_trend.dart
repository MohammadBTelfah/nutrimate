import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/body_report.dart';
import 'body_widgets.dart';

/// Weight, fat mass and muscle mass on one chart (all kg), with the change since the first visit.
/// Shows at a glance whether the weight lost is fat or muscle.
class CompositionTrend extends StatelessWidget {
  const CompositionTrend({super.key, required this.visits});

  /// Confirmed visits in chronological order.
  final List<BodyReport> visits;

  static const series = [
    ('weight', AppColors.secondary),
    ('bodyFatMass', AppColors.accent),
    ('skeletalMuscleMass', AppColors.green300),
  ];

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final rows = [for (final v in visits) if (v.metric('weight') != null) v];
    if (rows.length < 2) return const SizedBox.shrink();
    final df = DateFormat.Md(Localizations.localeOf(context).toLanguageTag());

    final lines = <(String, Color, List<FlSpot>)>[
      for (final (key, color) in series)
        (key, key == 'weight' ? context.strong : color, [for (final (i, v) in rows.indexed) if (v.metric(key) case final m? when m.unit == 'kg') FlSpot(i.toDouble(), m.value)]),
    ].where((l) => l.$3.length >= 2).toList();
    final ys = [for (final l in lines) for (final s in l.$3) s.y];
    final lo = ys.reduce((a, b) => a < b ? a : b), hi = ys.reduce((a, b) => a > b ? a : b);

    return Column(
      key: const Key('compositionTrend'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(t.compositionTrendTitle, style: text.titleMedium),
        const SizedBox(height: 4),
        Text(t.compositionTrendHint(fmtVisitDate(context, rows.first.visitDate)), style: text.bodySmall),
        const SizedBox(height: 12),
        SizedBox(
          height: 200,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: LineChart(
              LineChartData(
                minY: (lo - 3).floorToDouble(),
                maxY: (hi + 3).ceilToDouble(),
                gridData: const FlGridData(drawVerticalLine: false),
                borderData: FlBorderData(show: false),
                lineTouchData: const LineTouchData(enabled: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 36,
                      getTitlesWidget: (v, meta) => SideTitleWidget(meta: meta, child: Text(meta.formattedValue, style: text.labelSmall)),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: 1,
                      getTitlesWidget: (v, meta) {
                        final i = v.round();
                        if (i != v || i < 0 || i >= rows.length) return const SizedBox.shrink();
                        return SideTitleWidget(meta: meta, child: Text(df.format(rows[i].visitDate!), style: text.labelSmall));
                      },
                    ),
                  ),
                ),
                lineBarsData: [
                  for (final (_, color, spots) in lines)
                    LineChartBarData(spots: spots, color: color, barWidth: 3, dotData: const FlDotData()),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final (key, color, spots) in lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Container(width: 12, height: 12, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Expanded(child: Text(metricName(t, key))),
                Text(
                  fmtDelta(context, double.parse((spots.last.y - spots.first.y).toStringAsFixed(2)), 'kg'),
                  key: Key('trend_$key'),
                  style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
