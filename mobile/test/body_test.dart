import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrimate/features/auth/domain/auth_repository.dart';
import 'package:nutrimate/features/body_composition/data/body_reports_repository.dart';
import 'package:nutrimate/features/body_composition/domain/body_report.dart';
import 'package:nutrimate/features/profile/domain/health_profile.dart';

import 'app_test.dart' show tall;
import 'fakes.dart';
import 'plans_test.dart' show FakePicker, settleWithSpinner, teardown;

BodyReport visit(
  String id,
  DateTime? date,
  Map<String, double> m, {
  ReportStatus status = ReportStatus.confirmed,
  String? failureCode,
  List<String> warnings = const [],
  bool file = false,
}) =>
    BodyReport(
      id: id,
      status: status,
      visitDate: date,
      measurements: [for (final e in m.entries) Measurement(key: e.key, value: e.value, unit: specOf(e.key)!.unit)],
      aiWarnings: warnings,
      hasFile: file,
      failureCode: failureCode,
      canRetry: status == ReportStatus.failed,
      createdAt: DateTime.utc(2026, 12, 1),
    );

class FakeReports implements BodyReportsRepository {
  FakeReports(List<BodyReport> initial) : reports = {for (final r in initial) r.id: r};
  final Map<String, BodyReport> reports;
  final calls = <String>[];
  ReportDraft? saved;

  @override
  Future<List<BodyReport>> list() async => reports.values.toList();
  @override
  Future<BodyReport> get(String id) async => reports[id]!;
  @override
  Future<BodyReport> upload(Uint8List bytes, String filename) async {
    calls.add('upload:$filename');
    return reports['up1'] = visit('up1', null, const {}, status: ReportStatus.extracting);
  }

  @override
  Future<BodyReport> retry(String id) async {
    calls.add('retry:$id');
    return reports[id] = visit(id, null, const {}, status: ReportStatus.extracting);
  }

  BodyReport _save(String id, ReportDraft d) {
    saved = d;
    return reports[id] = BodyReport(
      id: id,
      status: ReportStatus.confirmed,
      visitDate: d.visitDate,
      measurements: d.measurements,
      createdAt: DateTime.utc(2026, 12, 1),
    );
  }

  @override
  Future<BodyReport> confirm(String id, ReportDraft draft) async => _save(id, draft);
  @override
  Future<BodyReport> createManual(ReportDraft draft) async => _save('typed', draft);
  @override
  Future<Uri> fileUrl(String id) async => Uri.parse('https://example.test/f');
  @override
  Future<void> delete(String id) async => reports.remove(id);
}

Future<void> openBody(WidgetTester tester, FakeReports reports, {String locale = 'en'}) async {
  tall(tester);
  await tester.pumpWidget(await buildApp(
    auth: FakeAuth(AuthStage.signedIn),
    profiles: FakeProfiles(bundle: ProfileBundle(sampleProfile, sampleEstimates)),
    reports: reports,
    picker: FakePicker(),
    prefs: {'app_locale': locale},
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('openBody')));
  await tester.pumpAndSettle();
}

final v1 = visit('v1', DateTime(2026, 9, 1), {'weight': 90, 'bodyFatPercent': 30, 'skeletalMuscleMass': 33});
final v2 = visit('v2', DateTime(2026, 11, 1), {'weight': 86, 'bodyFatPercent': 28, 'skeletalMuscleMass': 33, 'waist': 95});

void main() {
  group('models', () {
    test('parses API JSON and serializes a draft', () {
      final r = BodyReport.fromJson({
        'id': 'r1',
        'status': 'review',
        'visitDate': '2026-11-20',
        'device': 'InBody 570',
        'measurements': [
          {'key': 'weight', 'label': null, 'value': 85.4, 'unit': 'kg'},
          {'key': 'other', 'label': 'Phase angle', 'value': 5, 'unit': '°'},
        ],
        'corrections': [],
        'aiWarnings': ['x'],
        'source': {'mimeType': 'application/pdf', 'size': 10},
        'canRetry': false,
        'createdAt': '2026-12-01T00:00:00.000Z',
      });
      expect(r.metric('weight')!.value, 85.4);
      expect(r.metric('other:Phase angle')!.unit, '°');
      expect(r.hasFile, isTrue);
      final json = ReportDraft(visitDate: DateTime(2026, 3, 5), measurements: r.measurements).toJson();
      expect(json['visitDate'], '2026-03-05');
      expect(json['measurements'], [
        {'key': 'weight', 'value': 85.4},
        {'key': 'other', 'label': 'Phase angle', 'value': 5.0, 'unit': '°'},
      ]);
    });

    test('compareVisits lists metrics from either visit with deltas', () {
      final c = compareVisits(v1, v2);
      expect([for (final x in c) x.id], ['weight', 'bodyFatPercent', 'skeletalMuscleMass', 'waist']);
      expect(c.first.delta, -4);
      expect(c.last.from, isNull);
      expect(c.last.delta, isNull);
    });

    test('chronological keeps confirmed visits with dates, oldest first', () {
      final draft = visit('d', null, const {}, status: ReportStatus.review);
      expect([for (final r in chronological([v2, draft, v1])) r.id], ['v1', 'v2']);
    });
  });

  testWidgets('history shows visits and an interactive chart', (tester) async {
    await openBody(tester, FakeReports([v2, v1]));
    expect(find.byKey(const Key('report_v1')), findsOneWidget);
    expect(find.byKey(const Key('progressChart')), findsOneWidget);
    // waist is in only one visit, so it can't be charted
    expect(find.byKey(const Key('chart_waist')), findsNothing);
    await tester.tap(find.byKey(const Key('chart_bodyFatPercent')));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(find.byKey(const Key('chart_bodyFatPercent'))).selected, isTrue);
  });

  testWidgets('one visit: chart explains it needs two', (tester) async {
    await openBody(tester, FakeReports([v1]));
    expect(find.byKey(const Key('chartEmpty')), findsOneWidget);
  });

  testWidgets('upload opens the reading screen', (tester) async {
    final reports = FakeReports([]);
    await openBody(tester, reports);
    await tester.tap(find.byKey(const Key('addReport')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pickFile')));
    await settleWithSpinner(tester);
    expect(reports.calls, ['upload:plan.pdf']);
    expect(find.byKey(const Key('extracting')), findsOneWidget);
    await teardown(tester);
  });

  testWidgets('review: user edits the AI value, date and adds a metric, then confirms', (tester) async {
    final draft = visit('r1', DateTime(2026, 11, 20), {'weight': 85.4},
        status: ReportStatus.review, file: true, warnings: ['OUT_OF_RANGE:bodyFatPercent']);
    final reports = FakeReports([draft]);
    await openBody(tester, reports);
    await tester.tap(find.byKey(const Key('report_r1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('viewOriginal')), findsOneWidget);
    expect(find.textContaining('looks impossible'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('row0Value')), '84.9');
    await tester.tap(find.byKey(const Key('addMeasurement')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('row1Value')), '29.5');
    await tester.tap(find.byKey(const Key('saveReport')));
    await tester.pumpAndSettle();

    final d = reports.saved!;
    expect([for (final m in d.measurements) (m.key, m.value)], [('weight', 84.9), ('bodyFatPercent', 29.5)]);
    expect(d.visitDate, DateTime(2026, 11, 20));
    expect(find.byKey(const Key('metric_weight')), findsOneWidget);
    await teardown(tester);
  });

  testWidgets('review blocks impossible values and duplicate metrics', (tester) async {
    final draft = visit('r1', DateTime(2026, 11, 20), {'weight': 85.4}, status: ReportStatus.review);
    final reports = FakeReports([draft]);
    await openBody(tester, reports);
    await tester.tap(find.byKey(const Key('report_r1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('row0Value')), '900');
    await tester.tap(find.byKey(const Key('saveReport')));
    await tester.pumpAndSettle();
    expect(reports.saved, isNull);
    expect(find.text('Must be between 20.0 and 400.0'), findsOneWidget);
    await teardown(tester);
  });

  testWidgets('manual entry in Arabic saves an "other" measurement', (tester) async {
    final reports = FakeReports([]);
    await openBody(tester, reports, locale: 'ar');
    await tester.tap(find.byKey(const Key('addReport')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('manualEntry')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('row0Value')), '٨٤٫٥');
    await tester.tap(find.byKey(const Key('addMeasurement')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('row1Metric')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('row1Metric')));
    await tester.pumpAndSettle();
    final other = find.text('قياس آخر');
    await tester.scrollUntilVisible(other.last, 100, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(other.last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('row1Label')), 'زاوية الطور');
    await tester.enterText(find.byKey(const Key('row1Value')), '5.6');
    await tester.enterText(find.byKey(const Key('row1Unit')), '°');
    await tester.ensureVisible(find.byKey(const Key('saveReport')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('saveReport')));
    await tester.pumpAndSettle();
    final m = reports.saved!.measurements;
    expect(m.first.value, 84.5);
    expect((m.last.key, m.last.label, m.last.unit), ('other', 'زاوية الطور', '°'));
    expect(find.byKey(const Key('metric_other:زاوية الطور')), findsOneWidget);
    await teardown(tester);
  });

  testWidgets('failed report shows the reason and retries', (tester) async {
    final reports = FakeReports([visit('f1', null, const {}, status: ReportStatus.failed, failureCode: 'NOT_A_REPORT')]);
    await openBody(tester, reports);
    await tester.tap(find.byKey(const Key('report_f1')));
    await tester.pumpAndSettle();
    expect(find.textContaining('body composition report'), findsOneWidget);
    await tester.tap(find.byKey(const Key('retryExtraction')));
    await settleWithSpinner(tester);
    expect(reports.calls, ['retry:f1']);
    await teardown(tester);
  });

  testWidgets('compare: table of differences, plain summary and caveat', (tester) async {
    await openBody(tester, FakeReports([v2, v1]));
    await tester.tap(find.byKey(const Key('compareVisits')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('compareTable')), findsOneWidget);
    expect(find.text('−4 kg'), findsOneWidget);
    expect(find.text('• Your recorded Weight decreased by 4 kg.'), findsOneWidget);
    expect(find.text('• Your recorded Skeletal muscle mass did not change.'), findsOneWidget);
    expect(find.byKey(const Key('caveat')), findsOneWidget);
  });

  testWidgets('compare needs two visits', (tester) async {
    await openBody(tester, FakeReports([v1]));
    await tester.tap(find.byKey(const Key('compareVisits')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('compareEmpty')), findsOneWidget);
  });
}
