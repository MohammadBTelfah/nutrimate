import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/ui.dart';
import '../domain/body_report.dart';

String metricName(AppLocalizations t, String key, [String? label]) => switch (key) {
      'weight' => t.mWeight,
      'bodyFatPercent' => t.mBodyFatPercent,
      'bodyFatMass' => t.mBodyFatMass,
      'skeletalMuscleMass' => t.mSkeletalMuscleMass,
      'totalMuscleMass' => t.mTotalMuscleMass,
      'fatFreeMass' => t.mFatFreeMass,
      'bmi' => t.mBmi,
      'visceralFatLevel' => t.mVisceralFatLevel,
      'totalBodyWater' => t.mTotalBodyWater,
      'bmr' => t.mBmr,
      'waist' => t.mWaist,
      'hip' => t.mHip,
      'waistHipRatio' => t.mWaistHipRatio,
      'protein' => t.mProtein,
      'minerals' => t.mMinerals,
      'chest' => t.mChest,
      'arm' => t.mArm,
      'thigh' => t.mThigh,
      'inbodyScore' => t.mInbodyScore,
      'smi' => t.mSmi,
      'obesityDegree' => t.mObesityDegree,
      'recommendedCalories' => t.mRecommendedCalories,
      'targetWeight' => t.mTargetWeight,
      'weightControl' => t.mWeightControl,
      'fatControl' => t.mFatControl,
      'muscleControl' => t.mMuscleControl,
      _ => _segmentName(t, key) ?? label ?? t.mOther,
    };

String partName(AppLocalizations t, String part) => switch (part) {
      'RightArm' => t.partRightArm,
      'LeftArm' => t.partLeftArm,
      'Trunk' => t.partTrunk,
      'RightLeg' => t.partRightLeg,
      _ => t.partLeftLeg,
    };

String? _segmentName(AppLocalizations t, String key) {
  final m = RegExp(r'^(lean|fat)(RightArm|LeftArm|Trunk|RightLeg|LeftLeg)(Pct)?$').firstMatch(key);
  if (m == null) return null;
  final part = partName(t, m[2]!);
  return switch ((m[1], m[3] != null)) {
    ('lean', false) => t.segLean(part),
    ('lean', true) => t.segLeanPct(part),
    (_, false) => t.segFat(part),
    _ => t.segFatPct(part),
  };
}

/// Localized unit for canonical units; free-text units ("other") shown as-is.
String unitText(AppLocalizations t, String unit) => switch (unit) {
      'kg' => t.unitKg,
      'cm' => t.unitCm,
      'L' => t.unitL,
      'kcal' => t.unitKcal,
      'kg/m²' => t.unitBmi,
      'level' || 'ratio' || 'points' => '',
      _ => unit,
    };

String fmtValue(BuildContext context, num v, [String unit = '']) {
  final t = AppLocalizations.of(context);
  final n = NumberFormat('#,##0.##', Localizations.localeOf(context).toLanguageTag()).format(v);
  final u = unitText(t, unit);
  return u.isEmpty ? n : (u == '%' ? '$n%' : '$n $u');
}

String fmtDelta(BuildContext context, double d, String unit) =>
    d == 0 ? fmtValue(context, 0, unit) : '${d > 0 ? '+' : '−'}${fmtValue(context, d.abs(), unit)}';

String fmtVisitDate(BuildContext context, DateTime? d) {
  final t = AppLocalizations.of(context);
  return d == null ? t.noVisitDate : DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag()).format(d);
}

class ReportStatusChip extends StatelessWidget {
  const ReportStatusChip({super.key, required this.status});
  final ReportStatus status;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final (label, color) = switch (status) {
      ReportStatus.extracting => (t.statusExtracting, scheme.outline),
      ReportStatus.review => (t.statusReview, scheme.tertiary),
      ReportStatus.confirmed => (t.statusConfirmed, scheme.primary),
      ReportStatus.failed => (t.statusFailed, scheme.error),
    };
    return Chip(
      label: Text(label),
      labelStyle: TextStyle(color: color, fontWeight: FontWeight.w600),
      side: BorderSide(color: color),
      visualDensity: VisualDensity.compact,
    );
  }
}

/// Read-only list of a visit's measurements.
class MeasurementList extends StatelessWidget {
  const MeasurementList({super.key, required this.measurements});
  final List<Measurement> measurements;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          children: [
            for (final (i, m) in measurements.indexed) ...[
              if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
              ListTile(
                key: Key('metric_${m.id}'),
                dense: true,
                title: Text(metricName(t, m.key, m.label), style: Theme.of(context).textTheme.bodyMedium),
                subtitle: m.hasRange ? RangeBar(measurement: m) : null,
                trailing: Text(
                  fmtValue(context, m.value, m.unit),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Plain-language description of recorded changes (no claims beyond the numbers).
List<String> changeSentences(BuildContext context, List<MetricChange> changes) {
  final t = AppLocalizations.of(context);
  const keys = ['weight', 'bodyFatPercent', 'bodyFatMass', 'skeletalMuscleMass', 'totalMuscleMass', 'waist'];
  return [
    for (final c in changes)
      if (keys.contains(c.key) && c.delta != null)
        switch (c.delta!) {
          0 => t.changeSame(metricName(t, c.key)),
          > 0 => t.changeUp(metricName(t, c.key), fmtValue(context, c.delta!, c.unit)),
          _ => t.changeDown(metricName(t, c.key), fmtValue(context, c.delta!.abs(), c.unit)),
        },
  ];
}

/// Where a value sits against the device's printed normal range: Under / Normal / Over.
class RangeBar extends StatelessWidget {
  const RangeBar({super.key, required this.measurement});
  final Measurement measurement;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final m = measurement;
    final low = m.low!, high = m.high!, v = m.value;
    final span = (high - low).abs() < 1e-9 ? 1.0 : high - low;
    // Three equal zones; positions outside the range are squeezed into the outer zones.
    final pos = v < low
        ? (1 / 3) * (1 - ((low - v) / span).clamp(0.0, 1.0))
        : v > high
            ? 2 / 3 + (1 / 3) * ((v - high) / span).clamp(0.0, 1.0)
            : 1 / 3 + (1 / 3) * ((v - low) / span);
    final (label, color) = v < low
        ? (t.rangeUnder, AppColors.accent)
        : v > high
            ? (t.rangeOver, AppColors.accent)
            : (t.rangeNormal, context.muted);
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, c) => SizedBox(
              height: 14,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    top: 4,
                    bottom: 4,
                    child: Row(
                      children: [
                        for (final (i, zone) in [context.softSurface, AppColors.green300, context.softSurface].indexed)
                          Expanded(
                            child: Container(
                              margin: EdgeInsetsDirectional.only(end: i < 2 ? 2 : 0),
                              decoration: BoxDecoration(color: zone, borderRadius: BorderRadius.circular(3)),
                            ),
                          ),
                      ],
                    ),
                  ),
                  PositionedDirectional(
                    start: (c.maxWidth * pos - 7).clamp(0.0, c.maxWidth - 14),
                    top: 0,
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$label · ${t.normalRange(fmtValue(context, low), fmtValue(context, high, m.unit))}',
            key: Key('range_${m.id}'),
            style: text.bodySmall?.copyWith(color: color, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// A confirmed InBody-style visit: score, main values with ranges, weight control and segments.
class ReportSections extends StatelessWidget {
  const ReportSections({super.key, required this.measurements});
  final List<Measurement> measurements;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    Measurement? get(String key) => measurements.where((m) => m.key == key).firstOrNull;
    final score = get('inbodyScore');
    final groupOf = {for (final s in metricSpecs) s.key: s.group};
    final main = [for (final m in measurements) if (m.key != 'inbodyScore' && (groupOf[m.key] ?? MetricGroup.main) == MetricGroup.main) m];
    final control = [for (final m in measurements) if (groupOf[m.key] == MetricGroup.control) m];

    Widget segmentCard(String prefix, String title) {
      final rows = [
        for (final p in segmentParts)
          if (get('$prefix$p') != null || get('$prefix${p}Pct') != null) (p, get('$prefix$p'), get('$prefix${p}Pct')),
      ];
      if (rows.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(title),
          AppCard(
            key: Key('segments_$prefix'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, (p, kg, pct)) in rows.indexed) ...[
                  if (i > 0) const Divider(height: 16),
                  Row(
                    children: [
                      Expanded(child: Text(partName(t, p), style: text.bodyMedium)),
                      SizedBox(
                        width: 84,
                        child: Text(kg == null ? '—' : fmtValue(context, kg.value, kg.unit),
                            textAlign: TextAlign.end, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                      ),
                      SizedBox(
                        width: 84,
                        child: Text(pct == null ? '—' : fmtValue(context, pct.value, pct.unit),
                            textAlign: TextAlign.end, style: text.bodyMedium?.copyWith(color: context.muted)),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                Text(t.segPctNote, style: text.bodySmall?.copyWith(color: context.muted)),
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (score != null)
          AppCard(
            key: const Key('inbodyScore'),
            child: Row(
              children: [
                const IconBadge(Icons.insights_rounded),
                const SizedBox(width: 12),
                Expanded(child: Text(t.mInbodyScore, style: text.titleMedium)),
                Text(t.scoreOutOf(fmtValue(context, score.value)), style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              ],
            ),
          ),
        if (main.isNotEmpty) MeasurementList(measurements: main),
        if (control.isNotEmpty) ...[
          SectionTitle(t.weightControlTitle),
          AppCard(
            key: const Key('weightControl'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final m in control)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(child: Text(metricName(t, m.key), style: text.bodyMedium)),
                        Text(
                          m.key == 'targetWeight' ? fmtValue(context, m.value, m.unit) : fmtDelta(context, m.value, m.unit),
                          style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                Text(t.controlNote, style: text.bodySmall?.copyWith(color: context.muted)),
              ],
            ),
          ),
        ],
        segmentCard('lean', t.segmentalLeanTitle),
        segmentCard('fat', t.segmentalFatTitle),
      ],
    );
  }
}

/// Tells the user their profile weight now follows this visit.
void showWeightUpdated(BuildContext context, BodyReport saved) {
  final kg = saved.profileWeightKg;
  if (kg == null) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(AppLocalizations.of(context).weightUpdated(fmtValue(context, kg, 'kg')))),
  );
}
