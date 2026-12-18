import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrimate/features/auth/domain/auth_repository.dart';
import 'package:nutrimate/features/fasting/domain/fast.dart';
import 'package:nutrimate/features/nutrition_plans/domain/nutrition_plan.dart';
import 'package:nutrimate/features/profile/domain/health_profile.dart';

import 'app_test.dart' show tall;
import 'assistant_test.dart' show FakeAssistant;
import 'body_test.dart' show FakeReports, visit;
import 'fakes.dart';
import 'plans_test.dart' show FakePlans;
import 'tracking_test.dart' show tapKey;

Future<FakeNotifier> open(WidgetTester tester, {FakeFasting? fasting, FakeReports? reports, FakeAssistant? assistant}) async {
  tall(tester);
  final notifier = FakeNotifier();
  await tester.pumpWidget(await buildApp(
    auth: FakeAuth(AuthStage.signedIn),
    profiles: FakeProfiles(bundle: ProfileBundle(sampleProfile, sampleEstimates)),
    plans: FakePlans([]),
    reports: reports,
    fasting: fasting,
    assistant: assistant,
    notifier: notifier,
    prefs: {'app_locale': 'en'},
  ));
  await tester.pumpAndSettle();
  return notifier;
}

void main() {
  testWidgets('fasting: pick 18:6, start, see the timer and goal notification, end it', (tester) async {
    final fasting = FakeFasting();
    final notifier = await open(tester, fasting: fasting);
    await tapKey(tester, 'openMenu');
    await tapKey(tester, 'nav_fasting');
    await tapKey(tester, 'protocol_18');
    await tester.tap(find.byKey(const Key('startFast')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(fasting.startedTarget, 18);
    expect(find.byKey(const Key('fastRunning')), findsOneWidget);
    expect(find.text('00:00:00'), findsOneWidget);
    expect(find.text('18:00:00 left'), findsOneWidget);
    expect(notifier.scheduled[fastNotificationId]!.at, fixedNow.add(const Duration(hours: 18)));
    expect(notifier.scheduled[fastNotificationId]!.route, '/fasting');

    await tester.tap(find.byKey(const Key('endFast')));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byKey(const Key('endFastConfirm')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const Key('startFast')), findsOneWidget);
    expect(find.byKey(const Key('fast_f1')), findsOneWidget);
    expect(notifier.scheduled.containsKey(fastNotificationId), isFalse);
  });

  test('activating a plan sends day 1 as the start day', () {
    const draft = PlanDraft(title: 'Week 2', meals: [], startDay: '2026-12-17');
    expect(draft.toJson(activate: true)['cycleStart'], '2026-12-17');
    expect(draft.toJson(activate: false).containsKey('cycleStart'), isFalse);
  });

  testWidgets('new InBody visit: change since last visit and an automatic explanation', (tester) async {
    final older = visit('v1', DateTime(2026, 12, 10), {'weight': 81.2, 'bodyFatMass': 21.7, 'skeletalMuscleMass': 33});
    final newer = visit('v2', DateTime(2026, 12, 17), {'weight': 80, 'bodyFatMass': 20.5, 'skeletalMuscleMass': 33});
    final assistant = FakeAssistant();
    await open(tester, reports: FakeReports([newer, older]), assistant: assistant);
    await tapKey(tester, 'openBody');
    await tapKey(tester, 'report_v2');

    await tester.scrollUntilVisible(find.byKey(const Key('visitChanges')), 200);
    expect(find.text('−1.2 kg'), findsNWidgets(2));
    expect(find.byKey(const Key('change_skeletalMuscleMass')), findsOneWidget);
    expect(find.text('7 days between the two visits.'), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const Key('reportExplanation')), 200);
    expect(assistant.explained, ['v2']);
    expect(find.text('You lost fat and kept muscle'), findsOneWidget);

    // An older visit is explained only on request.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tapKey(tester, 'report_v1');
    await tester.scrollUntilVisible(find.byKey(const Key('explainReport')), 200);
    expect(assistant.explained, ['v2']);
  });
}
