import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrimate/core/validation/validators.dart';
import 'package:nutrimate/features/body_composition/domain/body_report.dart';

import 'body_test.dart' show FakeReports, openBody;
import 'plans_test.dart' show teardown;

// Sample values only (not taken from any real report).
BodyReport inbody({ReportStatus status = ReportStatus.confirmed}) => BodyReport(
      id: 'ib1',
      status: status,
      visitDate: DateTime(2026, 12, 1),
      measurements: const [
        Measurement(key: 'inbodyScore', value: 72, unit: 'points'),
        Measurement(key: 'weight', value: 80, unit: 'kg', low: 60, high: 75),
        Measurement(key: 'totalBodyWater', value: 40, unit: 'L', low: 38, high: 46),
        Measurement(key: 'targetWeight', value: 72, unit: 'kg'),
        Measurement(key: 'fatControl', value: -8, unit: 'kg'),
        Measurement(key: 'muscleControl', value: 2.5, unit: 'kg'),
        Measurement(key: 'leanRightArm', value: 3.2, unit: 'kg'),
        Measurement(key: 'leanRightArmPct', value: 104, unit: '%'),
        Measurement(key: 'fatTrunk', value: 12, unit: 'kg'),
      ],
      createdAt: DateTime.utc(2026, 12, 1),
    );

void main() {
  test('ranges round-trip; segment and control metrics are known', () {
    const m = Measurement(key: 'weight', value: 80, unit: 'kg', low: 60, high: 75);
    expect(m.toJson(), {'key': 'weight', 'value': 80.0, 'low': 60.0, 'high': 75.0});
    expect(Measurement.fromJson(m.toJson()..['unit'] = 'kg').hasRange, isTrue);
    expect(specOf('fatLeftLegPct')!.group, MetricGroup.segment);
    expect(specOf('weightControl')!.min, -300);
    expect(parseNumber('-59.4', signed: true), -59.4);
    expect(parseNumber('−3', signed: true), -3);
    expect(parseNumber('-3'), isNull);
  });

  testWidgets('confirmed InBody report: score, ranges, weight control, segments', (tester) async {
    await openBody(tester, FakeReports([inbody()]));
    await tester.tap(find.byKey(const Key('report_ib1')));
    await tester.pumpAndSettle();

    expect(find.text('72/100'), findsOneWidget);
    expect(find.text('Above normal · Normal range 60–75 kg'), findsOneWidget);
    expect(find.text('Within normal · Normal range 38–46 L'), findsOneWidget);

    await tester.scrollUntilVisible(find.byKey(const Key('weightControl')), 200);
    expect(find.text('−8 kg'), findsOneWidget);
    expect(find.text('+2.5 kg'), findsOneWidget);
    // Control and segment values are not repeated in the main list.
    expect(find.byKey(const Key('metric_fatControl')), findsNothing);

    await tester.scrollUntilVisible(find.byKey(const Key('segments_fat')), 200);
    expect(find.byKey(const Key('segments_lean')), findsOneWidget);
    expect(find.text('104%'), findsOneWidget);
    expect(find.text('Trunk'), findsOneWidget);
    await teardown(tester);
  });

  testWidgets('review keeps the printed range and accepts a negative control value', (tester) async {
    final reports = FakeReports([inbody(status: ReportStatus.review)]);
    await openBody(tester, reports);
    await tester.tap(find.byKey(const Key('report_ib1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('row4Value')), '-9');
    await tester.ensureVisible(find.byKey(const Key('saveReport')));
    await tester.tap(find.byKey(const Key('saveReport')));
    await tester.pumpAndSettle();

    final saved = reports.saved!.measurements;
    expect(saved.firstWhere((m) => m.key == 'weight').toJson(), containsPair('low', 60.0));
    expect(saved.firstWhere((m) => m.key == 'fatControl').value, -9);
    await teardown(tester);
  });
}
