import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrimate/features/auth/domain/auth_repository.dart';
import 'package:nutrimate/features/measurements/domain/measurement.dart';
import 'package:nutrimate/features/profile/domain/health_profile.dart';

import 'app_test.dart' show tall;
import 'fakes.dart';
import 'plans_test.dart' show FakePlans;

Future<void> openProgress(WidgetTester tester, FakeMeasurements m, {String locale = 'en'}) async {
  tall(tester);
  await tester.pumpWidget(await buildApp(
    auth: FakeAuth(AuthStage.signedIn),
    profiles: FakeProfiles(bundle: ProfileBundle(sampleProfile, sampleEstimates)),
    plans: FakePlans([]),
    measurements: m,
    prefs: {'app_locale': locale},
  ));
  await tester.pumpAndSettle();
  await tap(tester, 'openProgress');
}

Future<void> tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

final report = SeriesPoint(date: DateTime(2026, 12, 1), value: 90, source: 'body-report', id: 'r1');

void main() {
  test('series JSON keeps the source of each point and the progress', () {
    final s = Series.fromJson({
      'metric': 'weight',
      'unit': 'kg',
      'target': 78,
      'points': [
        {'date': '2026-09-01', 'value': 90, 'source': 'body-report', 'id': 'r1', 'note': null},
        {'date': '2026-12-01', 'value': 84, 'source': 'home', 'id': 'e1', 'note': 'morning'},
      ],
      'progress': {'start': 90, 'current': 84, 'target': 78, 'toGoKg': 6, 'percent': 50},
    });
    expect(s.points.first.fromReport, isTrue);
    expect(s.points.last.note, 'morning');
    expect(s.progress!.percent, 50);
    const m = NewMeasurement(type: 'waist', value: 34, unit: 'in', date: '2026-12-17', source: 'gym');
    expect(m.toJson(), {'type': 'waist', 'value': 34.0, 'unit': 'in', 'date': '2026-12-17', 'source': 'gym'});
  });

  testWidgets('add weight in lb: saved for today, chart and progress update; delete own entry', (tester) async {
    final m = FakeMeasurements(reportPoints: [report], target: 78);
    await openProgress(tester, m);
    expect(m.calls.last, 'weight:2026-11-18');
    expect(find.byKey(const Key('seriesChart')), findsOneWidget);
    expect(find.byKey(const Key('point_r1')), findsOneWidget);
    expect(find.byKey(const Key('deletePoint_r1')), findsNothing, reason: 'report values are edited in the report');

    await tap(tester, 'addMeasurement');
    await tap(tester, 'entryUnit');
    await tester.tap(find.text('lb').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('entryValue')), '1000');
    await tap(tester, 'saveEntry');
    expect(m.created, isEmpty, reason: 'out of range');
    await tester.enterText(find.byKey(const Key('entryValue')), '185');
    await tester.enterText(find.byKey(const Key('entryNote')), 'morning');
    await tap(tester, 'saveEntry');

    expect(m.created.single.toJson(),
        {'type': 'weight', 'value': 185.0, 'unit': 'lb', 'date': fixedDay, 'source': 'home', 'note': 'morning'});
    expect(find.byKey(const Key('point_e0')), findsOneWidget);
    expect(find.byKey(const Key('progressCard')), findsOneWidget);
    expect(find.textContaining('of the way'), findsOneWidget);

    await tap(tester, 'deletePoint_e0');
    await tap(tester, 'confirmDelete');
    expect(m.entries, isEmpty);
    expect(find.byKey(const Key('point_e0')), findsNothing);
  });

  testWidgets('waist entry, metric switch, all-time range, report-only metric', (tester) async {
    final m = FakeMeasurements();
    await openProgress(tester, m);
    await tap(tester, 'metric_waist');
    expect(find.byKey(const Key('noPoints')), findsOneWidget);
    await tap(tester, 'addMeasurement');
    await tester.enterText(find.byKey(const Key('entryValue')), '92');
    await tap(tester, 'saveEntry');
    expect(m.created.single.type, 'waist');
    expect(m.created.single.unit, 'cm');
    expect(find.byKey(const Key('progressCard')), findsNothing);

    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(m.calls.last, 'waist:null');

    await tap(tester, 'metric_skeletalMuscleMass');
    expect(find.text('This comes from body composition reports. Add a visit to see it here.'), findsOneWidget);
  });

  testWidgets('Arabic labels', (tester) async {
    await openProgress(tester, FakeMeasurements(reportPoints: [report]), locale: 'ar');
    expect(find.text('الوزن والقياسات'), findsWidgets);
    expect(find.textContaining('تقرير تحليل الجسم'), findsOneWidget);
  });
}
