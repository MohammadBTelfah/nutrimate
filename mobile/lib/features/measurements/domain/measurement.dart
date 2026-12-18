/// Metrics shown on the progress screen. [entry] = user can record it by hand;
/// [inputUnits] = units the user can type (converted by the server).
class MetricDef {
  const MetricDef(this.key, this.unit, {this.entry = true, this.inputUnits = const [], this.min = 0, this.max = 1000});
  final String key, unit;
  final bool entry;
  final List<String> inputUnits;
  final double min, max;
}

const progressMetrics = <MetricDef>[
  MetricDef('weight', 'kg', inputUnits: ['kg', 'lb'], min: 20, max: 400),
  MetricDef('bodyFatPercent', '%', inputUnits: ['%'], min: 1, max: 80),
  MetricDef('bodyFatMass', 'kg', entry: false),
  MetricDef('skeletalMuscleMass', 'kg', entry: false),
  MetricDef('waist', 'cm', inputUnits: ['cm', 'in'], min: 30, max: 250),
  MetricDef('hip', 'cm', inputUnits: ['cm', 'in'], min: 30, max: 250),
  MetricDef('chest', 'cm', inputUnits: ['cm', 'in'], min: 40, max: 250),
  MetricDef('arm', 'cm', inputUnits: ['cm', 'in'], min: 10, max: 100),
  MetricDef('thigh', 'cm', inputUnits: ['cm', 'in'], min: 20, max: 150),
];
MetricDef metricDef(String key) => progressMetrics.firstWhere((m) => m.key == key);

const measurementSources = ['home', 'clinic', 'gym', 'other'];

/// Range in the canonical unit for a typed value in [unit].
(double, double) rangeIn(MetricDef m, String unit) => switch (unit) {
      'lb' => (m.min / 0.45359237, m.max / 0.45359237),
      'in' => (m.min / 2.54, m.max / 2.54),
      _ => (m.min, m.max),
    };

class SeriesPoint {
  const SeriesPoint({required this.date, required this.value, required this.source, required this.id, this.note});
  final DateTime date;
  final double value;

  /// home / clinic / gym / other for the user's entries; body-report for reports.
  final String source;
  final String id;
  final String? note;
  bool get fromReport => source == 'body-report';
}

class WeightProgress {
  const WeightProgress({required this.start, required this.current, required this.target, required this.toGoKg, this.percent});
  final double start, current, target, toGoKg;
  final int? percent;
}

class Series {
  const Series({required this.metric, required this.unit, required this.points, this.target, this.progress});
  final String metric, unit;
  final List<SeriesPoint> points;
  final double? target;
  final WeightProgress? progress;

  factory Series.fromJson(Map<String, dynamic> j) {
    final p = j['progress'] as Map<String, dynamic>?;
    double d(Object? v) => (v as num).toDouble();
    return Series(
      metric: j['metric'] as String,
      unit: j['unit'] as String,
      points: [
        for (final x in (j['points'] as List))
          SeriesPoint(
            date: DateTime.parse(x['date'] as String),
            value: d(x['value']),
            source: x['source'] as String,
            id: x['id'] as String,
            note: x['note'] as String?,
          ),
      ],
      target: (j['target'] as num?)?.toDouble(),
      progress: p == null
          ? null
          : WeightProgress(
              start: d(p['start']),
              current: d(p['current']),
              target: d(p['target']),
              toGoKg: d(p['toGoKg']),
              percent: (p['percent'] as num?)?.toInt(),
            ),
    );
  }
}

class NewMeasurement {
  const NewMeasurement({required this.type, required this.value, required this.unit, required this.date, required this.source, this.note});
  final String type, unit, date, source;
  final double value;
  final String? note;

  Map<String, dynamic> toJson() =>
      {'type': type, 'value': value, 'unit': unit, 'date': date, 'source': source, 'note': ?note};
}
