import 'dart:typed_data';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrimate/features/auth/domain/auth_repository.dart';
import 'package:nutrimate/features/fasting/domain/fast.dart';
import 'package:nutrimate/features/nutrition_plans/domain/nutrition_plan.dart';
import 'package:nutrimate/features/profile/domain/health_profile.dart';
import 'package:nutrimate/features/reminders/domain/reminders.dart';
import 'package:nutrimate/features/report/presentation/report_screen.dart';
import 'package:nutrimate/features/shopping/domain/shopping_list.dart';
import 'package:nutrimate/features/tracking/domain/tracking.dart';
import 'package:nutrimate/features/widget/home_widget_sync.dart';
import 'package:nutrimate/l10n/app_localizations.dart';
import 'package:pdf/widgets.dart' as pw;

import 'app_test.dart' show tall;
import 'body_test.dart' show FakeReports, visit;
import 'fakes.dart';
import 'plans_test.dart' show FakePlans, plan;
import 'tracking_test.dart' show tapKey;

const _noCalories = [
  PlanMeal(id: 'b', name: 'Breakfast', time: '08:00', items: [PlanItem(name: 'Labneh', quantity: 2, unit: 'tbsp')]),
  PlanMeal(id: 'l', name: 'Lunch', time: '13:00', calories: 600, items: [PlanItem(name: 'Rice', quantity: 150, unit: 'g')]),
];

Future<void> open(WidgetTester tester, {FakePlans? plans, FakeReports? reports, FakeFasting? fasting, List<Override> overrides = const []}) async {
  tall(tester);
  await tester.pumpWidget(await buildApp(
    auth: FakeAuth(AuthStage.signedIn),
    profiles: FakeProfiles(bundle: ProfileBundle(sampleProfile, sampleEstimates)),
    plans: plans ?? FakePlans([]),
    reports: reports,
    fasting: fasting,
    prefs: {'app_locale': 'en'},
    overrides: overrides,
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('plan meals without calories are estimated once, shown as AI estimates', (tester) async {
    final plans = FakePlans([plan('p1', active: true, meals: _noCalories)]);
    await open(tester, plans: plans);
    await tapKey(tester, 'openMenu');
    await tapKey(tester, 'nav_plans');
    await tapKey(tester, 'plan_p1');

    expect(plans.estimated, ['p1']);
    expect(find.byKey(const Key('estimateTag_b')), findsOneWidget);
    expect(find.byKey(const Key('estimateTag_l')), findsNothing); // written calories stay as written
    expect(find.text('~450 kcal'), findsOneWidget);
    expect(find.byKey(const Key('estimateCard')), findsNothing);
  });

  test('shopping list adds up a week, repeating daily meals', () {
    final p = plan('p', meals: const [
      PlanMeal(name: 'Breakfast', items: [PlanItem(name: 'Eggs', quantity: 2, unit: 'piece')]),
      PlanMeal(name: 'Lunch', day: 1, items: [PlanItem(name: 'Rice', quantity: 150, unit: 'g')]),
      PlanMeal(name: 'Lunch', day: 2, items: [PlanItem(name: 'rice ', quantity: 100, unit: 'g'), PlanItem(name: 'Salad')]),
    ]);
    final list = {for (final i in shoppingList(p)) i.name: i};
    expect(list['Eggs']!.quantity, 4); // every day × 2 days
    expect(list['Rice']!.quantity, 250);
    expect(list['Rice']!.times, 2);
    expect(list['Salad']!.quantity, isNull);
  });

  testWidgets('shopping list ticks are kept', (tester) async {
    await open(tester, plans: FakePlans([plan('p1', active: true)]));
    await tapKey(tester, 'openMenu');
    await tapKey(tester, 'nav_shopping');
    expect(find.text('2 of 2 left'), findsOneWidget);
    await tester.tap(find.byKey(const Key('shop_rice|g')));
    await tester.pumpAndSettle();
    expect(find.text('1 of 2 left'), findsOneWidget);
  });

  test('fasting pauses meal reminders until the goal and opens an eating window after', () {
    final start = DateTime(2026, 12, 17, 20);
    final running = FastingState(current: Fast(id: 'f', startedAt: start, targetHours: 16), history: const []);
    expect(fastingStatus(running, start), (fasting: true, until: DateTime(2026, 12, 18, 12)));

    final done = FastingState(current: null, history: [Fast(id: 'f', startedAt: start, targetHours: 16, endedAt: DateTime(2026, 12, 18, 12))]);
    expect(fastingStatus(done, DateTime(2026, 12, 18, 13)), (fasting: false, until: DateTime(2026, 12, 18, 20)));
    expect(fastingStatus(done, DateTime(2026, 12, 18, 21)), isNull);

    final list = [
      PlannedReminder(id: 1000, at: DateTime(2026, 12, 18, 8), kind: ReminderKind.meal, mealName: 'B', mealTime: '08:00'),
      PlannedReminder(id: 5000, at: DateTime(2026, 12, 18, 9), kind: ReminderKind.water),
      PlannedReminder(id: 1001, at: DateTime(2026, 12, 18, 13), kind: ReminderKind.meal, mealName: 'L', mealTime: '13:00'),
    ];
    expect(skipDuringFast(list, DateTime(2026, 12, 18, 12)).map((r) => r.id), [5000, 1001]);
    expect(skipDuringFast(list, null), list);
  });

  testWidgets('home shows the fasting strip', (tester) async {
    final fasting = FakeFasting()..current = Fast(id: 'f', startedAt: fixedNow.subtract(const Duration(hours: 2)), targetHours: 16);
    await open(tester, fasting: fasting);
    expect(find.byKey(const Key('fastingStrip')), findsOneWidget);
  });

  testWidgets('body screen shows weight, fat and muscle together', (tester) async {
    final reports = FakeReports([
      visit('v2', DateTime(2026, 12, 17), {'weight': 80, 'bodyFatMass': 20.5, 'skeletalMuscleMass': 33.2}),
      visit('v1', DateTime(2026, 12, 10), {'weight': 81.5, 'bodyFatMass': 21.7, 'skeletalMuscleMass': 33}),
    ]);
    await open(tester, reports: reports);
    await tapKey(tester, 'openBody');
    await tester.ensureVisible(find.byKey(const Key('compositionTrend')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('trend_weight')), findsOneWidget);
    expect((tester.widget(find.byKey(const Key('trend_bodyFatMass'))) as Text).data, contains('1.2'));
  });

  testWidgets('dietitian report builds a PDF and hands it to the share sheet', (tester) async {
    Uint8List? shared;
    String? name;
    await open(
      tester,
      plans: FakePlans([plan('p1', active: true)]),
      reports: FakeReports([visit('v1', DateTime(2026, 12, 10), {'weight': 81.5})]),
      overrides: [
        reportFontsProvider.overrideWithValue((_) async => (base: pw.Font.helvetica(), bold: pw.Font.helveticaBold(), fallback: <pw.Font>[])),
        reportSharerProvider.overrideWithValue((bytes, filename) async {
          shared = bytes;
          name = filename;
        }),
      ],
    );
    await tapKey(tester, 'openMenu');
    await tapKey(tester, 'nav_report');
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('makeReport')));
      for (var i = 0; i < 50 && shared == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reportError')), findsNothing);
    expect(name, 'nutrimate-report-2026-12-17.pdf');
    expect(String.fromCharCodes(shared!.take(4)), '%PDF');
  });

  testWidgets("home goal follows the plan's daily total", (tester) async {
    tall(tester);
    await tester.pumpWidget(await buildApp(
      auth: FakeAuth(AuthStage.signedIn),
      profiles: FakeProfiles(bundle: ProfileBundle(sampleProfile, sampleEstimates)),
      plans: FakePlans([]),
      tracking: FakeTracking(
        dash: const Dashboard(
          weightKg: 85,
          weightSource: 'profile',
          targetWeightKg: 78,
          targets: Nutrients(calories: 1802, proteinG: 110, carbsG: 190, fatG: 60),
          targetFromPlan: true,
          targetIsEstimate: true,
          planned: Totals(calories: 1802),
          plannedEstimated: true,
          consumed: Totals(),
          remainingCalories: 1802,
          waterMl: 0,
          waterGoalMl: null,
          plannedMeals: 5,
          eatenPlanned: 0,
          eaten: 0,
          skipped: 0,
          later: 0,
          upcoming: null,
          latestBody: null,
        ),
      ),
      prefs: {'app_locale': 'en'},
    ));
    await tester.pumpAndSettle();
    expect(find.text("Your plan's daily total · Estimate"), findsOneWidget);
    expect(find.textContaining('1,802'), findsWidgets);
    expect(find.textContaining('/ 110'), findsOneWidget);
  });

  test('home-screen widget lines', () {
    final t = lookupAppLocalizations(const Locale('en'));
    final l = widgetLines(t, waterMl: 1250, waterGoalMl: 2500, fast: (fasting: true, until: DateTime(2026, 12, 18, 12)));
    expect(l.water, 'Water: 1,250 / 2,500 ml');
    expect(l.fast, startsWith('Fasting until 12:00'));
    expect(widgetLines(t, waterMl: 0).fast, 'No fast running');
  });

  testWidgets('make me a plan asks first, then opens the AI plan with its label and a PDF download', (tester) async {
    final plans = FakePlans([plan('p1', active: true)]);
    Uint8List? shared;
    String? name;
    await open(tester, plans: plans, overrides: [
      reportFontsProvider.overrideWithValue((_) async => (base: pw.Font.helvetica(), bold: pw.Font.helveticaBold(), fallback: <pw.Font>[])),
      reportSharerProvider.overrideWithValue((bytes, filename) async {
        shared = bytes;
        name = filename;
      }),
    ]);
    await tapKey(tester, 'openMenu');
    await tapKey(tester, 'nav_plans');
    // A clear card on the plans list, not only inside the add menu.
    expect(find.byKey(const Key('generateCard')), findsOneWidget);
    await tapKey(tester, 'generateCardGo');
    // Paid call: nothing happens until the user confirms.
    expect(plans.generatedLang, isNull);
    await tapKey(tester, 'confirmGenerate');
    expect(plans.generatedLang, 'ar');
    expect(find.byKey(const Key('aiPlanBanner')), findsOneWidget);
    expect(find.byKey(const Key('day_7')), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('downloadPdf')));
      for (var i = 0; i < 50 && shared == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(name, 'nutrimate-plan.pdf');
    expect(String.fromCharCodes(shared!.take(4)), '%PDF');
  });

  testWidgets('a dietitian plan has no AI label but can still be downloaded', (tester) async {
    await open(tester, plans: FakePlans([plan('p1', active: true)]));
    await tapKey(tester, 'openMenu');
    await tapKey(tester, 'nav_plans');
    await tapKey(tester, 'plan_p1');
    expect(find.byKey(const Key('aiPlanBanner')), findsNothing);
    expect(find.byKey(const Key('downloadPdf')), findsOneWidget);
  });
}
