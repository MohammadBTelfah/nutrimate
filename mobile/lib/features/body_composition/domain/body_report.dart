enum ReportStatus { extracting, review, confirmed, failed }

/// Known metrics, in display order, with canonical unit and accepted range (mirrors the API).
enum MetricGroup { main, control, segment }

class MetricSpec {
  const MetricSpec(this.key, this.unit, this.min, this.max, [this.group = MetricGroup.main]);
  final String key;
  final String unit;
  final double min, max;
  final MetricGroup group;
}

/// Body parts of an InBody segmental analysis, in report order.
const segmentParts = ['RightArm', 'LeftArm', 'Trunk', 'RightLeg', 'LeftLeg'];

final metricSpecs = <MetricSpec>[
  MetricSpec('weight', 'kg', 20, 400),
  MetricSpec('bodyFatPercent', '%', 1, 80),
  MetricSpec('bodyFatMass', 'kg', 0.5, 300),
  MetricSpec('skeletalMuscleMass', 'kg', 5, 150),
  MetricSpec('totalMuscleMass', 'kg', 5, 200),
  MetricSpec('fatFreeMass', 'kg', 10, 250),
  MetricSpec('bmi', 'kg/m²', 8, 100),
  MetricSpec('visceralFatLevel', 'level', 1, 60),
  MetricSpec('totalBodyWater', 'L', 5, 150),
  MetricSpec('bmr', 'kcal', 500, 5000),
  MetricSpec('waist', 'cm', 30, 250),
  MetricSpec('hip', 'cm', 30, 250),
  MetricSpec('waistHipRatio', 'ratio', 0.4, 2),
  MetricSpec('protein', 'kg', 1, 50),
  MetricSpec('minerals', 'kg', 0.5, 20),
  MetricSpec('inbodyScore', 'points', 0, 100),
  MetricSpec('smi', 'kg/m²', 2, 25),
  MetricSpec('obesityDegree', '%', 30, 500),
  MetricSpec('recommendedCalories', 'kcal', 500, 8000),
  MetricSpec('targetWeight', 'kg', 20, 400, MetricGroup.control),
  MetricSpec('weightControl', 'kg', -300, 300, MetricGroup.control),
  MetricSpec('fatControl', 'kg', -300, 300, MetricGroup.control),
  MetricSpec('muscleControl', 'kg', -100, 100, MetricGroup.control),
  for (final (prefix, maxKg, maxPct) in const [('lean', 100.0, 500.0), ('fat', 150.0, 5000.0)])
    for (final part in segmentParts) ...[
      MetricSpec('$prefix$part', 'kg', 0, maxKg, MetricGroup.segment),
      MetricSpec('$prefix${part}Pct', '%', 0, maxPct, MetricGroup.segment),
    ],
];
const otherMetric = 'other';
MetricSpec? specOf(String key) => metricSpecs.where((s) => s.key == key).firstOrNull;

class Measurement {
  const Measurement({required this.key, this.label, required this.value, required this.unit, this.low, this.high});
  final String key;
  final String? label;
  final double value;
  final String unit;

  /// Normal range as printed by the device (never computed by the app).
  final double? low, high;
  bool get hasRange => low != null && high != null;

  /// Identity used to match the same metric across visits.
  String get id => key == otherMetric ? '$otherMetric:${label ?? ''}' : key;

  factory Measurement.fromJson(Map<String, dynamic> j) => Measurement(
        key: j['key'] as String,
        label: j['label'] as String?,
        value: (j['value'] as num).toDouble(),
        unit: (j['unit'] as String?) ?? '',
        low: (j['low'] as num?)?.toDouble(),
        high: (j['high'] as num?)?.toDouble(),
      );

  Map<String, dynamic> toJson() => {
        'key': key,
        if (key == otherMetric) 'label': label,
        'value': value,
        if (key == otherMetric && unit.isNotEmpty) 'unit': unit,
        if (key != otherMetric && hasRange) ...{'low': low, 'high': high},
      };
}

class Correction {
  const Correction({required this.key, this.label, this.from, this.to});
  final String key;
  final String? label;
  final double? from, to;

  factory Correction.fromJson(Map<String, dynamic> j) => Correction(
        key: j['key'] as String,
        label: j['label'] as String?,
        from: (j['from'] as num?)?.toDouble(),
        to: (j['to'] as num?)?.toDouble(),
      );
}

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;

class BodyReport {
  const BodyReport({
    required this.id,
    required this.status,
    this.visitDate,
    this.device,
    this.measurements = const [],
    this.corrections = const [],
    this.notes,
    this.aiWarnings = const [],
    this.hasFile = false,
    this.failureCode,
    this.canRetry = false,
    required this.createdAt,
    this.explanation,
    this.profileWeightKg,
  });

  /// Cached AI explanation of this visit (null until asked for).
  final ReportExplanation? explanation;

  /// Set on save when this visit's weight became the profile weight.
  final double? profileWeightKg;

  final String id;
  final ReportStatus status;
  final DateTime? visitDate;
  final String? device;
  final List<Measurement> measurements;
  final List<Correction> corrections;
  final String? notes;
  final List<String> aiWarnings;
  final bool hasFile;
  final String? failureCode;
  final bool canRetry;
  final DateTime createdAt;

  Measurement? metric(String id) => measurements.where((m) => m.id == id).firstOrNull;

  factory BodyReport.fromJson(Map<String, dynamic> j) => BodyReport(
        id: j['id'] as String,
        status: ReportStatus.values.byName(j['status'] as String),
        visitDate: _date(j['visitDate']),
        device: j['device'] as String?,
        measurements: [for (final m in (j['measurements'] as List? ?? [])) Measurement.fromJson(m as Map<String, dynamic>)],
        corrections: [for (final c in (j['corrections'] as List? ?? [])) Correction.fromJson(c as Map<String, dynamic>)],
        notes: j['notes'] as String?,
        aiWarnings: [for (final w in (j['aiWarnings'] as List? ?? [])) w as String],
        hasFile: j['source'] != null,
        failureCode: j['failureCode'] as String?,
        canRetry: j['canRetry'] as bool? ?? false,
        createdAt: _date(j['createdAt']) ?? DateTime.now(),
        explanation: j['explanation'] == null ? null : ReportExplanation.fromJson(j['explanation'] as Map<String, dynamic>),
        profileWeightKg: (j['profileWeightKg'] as num?)?.toDouble(),
      );
}

/// Plain-language explanation of a visit and its change since the previous one (written by AI).
class ReportExplanation {
  const ReportExplanation({required this.lang, this.previousId, required this.headline, this.changes = const [], this.meaning = const [], this.focus = const []});
  final String lang;
  final String? previousId;
  final String headline;
  final List<String> changes, meaning, focus;

  factory ReportExplanation.fromJson(Map<String, dynamic> j) {
    List<String> list(Object? v) => [for (final s in (v as List? ?? const [])) s as String];
    return ReportExplanation(
      lang: j['lang'] as String? ?? 'en',
      previousId: j['previousId'] as String?,
      headline: j['headline'] as String? ?? '',
      changes: list(j['changes']),
      meaning: list(j['meaning']),
      focus: list(j['focus']),
    );
  }
}

/// Main values shown in "change since last visit", in order.
const changeKeys = ['weight', 'bodyFatMass', 'bodyFatPercent', 'skeletalMuscleMass', 'visceralFatLevel', 'totalBodyWater', 'inbodyScore'];

/// The confirmed visit just before [r] (by visit date), if any.
BodyReport? previousVisit(Iterable<BodyReport> all, BodyReport r) {
  if (r.visitDate == null) return null;
  final before = chronological(all).where((x) => x.id != r.id && x.visitDate!.isBefore(r.visitDate!));
  return before.isEmpty ? null : before.last;
}

/// True when no confirmed visit is newer than [r].
bool isLatestVisit(Iterable<BodyReport> all, BodyReport r) =>
    r.visitDate != null && !chronological(all).any((x) => x.id != r.id && x.visitDate!.isAfter(r.visitDate!));

/// What the user confirms (or types in manually).
class ReportDraft {
  const ReportDraft({required this.visitDate, this.device, required this.measurements, this.notes});
  final DateTime visitDate;
  final String? device;
  final List<Measurement> measurements;
  final String? notes;

  Map<String, dynamic> toJson() => {
        'visitDate': '${visitDate.year.toString().padLeft(4, '0')}-${visitDate.month.toString().padLeft(2, '0')}-${visitDate.day.toString().padLeft(2, '0')}',
        if (device != null) 'device': device,
        'measurements': [for (final m in measurements) m.toJson()],
        if (notes != null) 'notes': notes,
      };
}

/// Confirmed visits in chronological order (oldest first).
List<BodyReport> chronological(Iterable<BodyReport> reports) =>
    reports.where((r) => r.status == ReportStatus.confirmed && r.visitDate != null).toList()
      ..sort((a, b) => a.visitDate!.compareTo(b.visitDate!));

class MetricChange {
  const MetricChange(this.id, this.key, this.label, this.unit, this.from, this.to);
  final String id, key;
  final String? label;
  final String unit;
  final double? from, to;
  double? get delta => from != null && to != null ? double.parse((to! - from!).toStringAsFixed(2)) : null;
}

/// Every metric present in either visit, known ones first in display order.
List<MetricChange> compareVisits(BodyReport older, BodyReport newer) {
  final ids = <String>{
    for (final s in metricSpecs)
      if (older.metric(s.key) != null || newer.metric(s.key) != null) s.key,
    for (final m in [...older.measurements, ...newer.measurements])
      if (m.key == otherMetric) m.id,
  };
  return [
    for (final id in ids)
      () {
        final a = older.metric(id), b = newer.metric(id);
        final any = (b ?? a)!;
        return MetricChange(id, any.key, any.label, any.unit, a?.value, b?.value);
      }(),
  ];
}
