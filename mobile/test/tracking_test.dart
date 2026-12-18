import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrimate/features/auth/domain/auth_repository.dart';
import 'package:nutrimate/features/profile/domain/health_profile.dart';
import 'package:nutrimate/features/tracking/domain/tracking.dart';

import 'app_test.dart' show tall;
import 'fakes.dart';
import 'plans_test.dart' show FakePlans, plan;

const rice = Food(
  id: 'rice',
  nameEn: 'Rice, white, cooked',
  nameAr: 'أرز أبيض مطبوخ',
  servingAmount: 100,
  servingUnit: 'g',
  nutrients: Nutrients(calories: 130, proteinG: 2.7, carbsG: 28.2, fatG: 0.3),
  source: 'USDA FoodData Central',
  verified: false,
  custom: false,
);

Future<void> openApp(WidgetTester tester, FakeTracking tracking, {FakePlans? plans, String locale = 'en'}) async {
  tall(tester);
  await tester.pumpWidget(await buildApp(
    auth: FakeAuth(AuthStage.signedIn),
    profiles: FakeProfiles(bundle: ProfileBundle(sampleProfile, sampleEstimates)),
    plans: plans ?? FakePlans([]),
    tracking: tracking,
    prefs: {'app_locale': locale},
  ));
  await tester.pumpAndSettle();
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  group('engine', () {
    test('scales and sums; unknown values make the total incomplete', () {
      final n = rice.nutrients.scaled(100, 150);
      expect((n.calories, n.proteinG, n.carbsG, n.fatG), (195.0, 4.1, 42.3, 0.5));
      final t = Totals.sum([n, const Nutrients(calories: 100)]);
      expect((t.calories, t.proteinG, t.incompleteItems), (295.0, 4.1, 1));
    });

    test('a database item sends only id and amount; the server computes values', () {
      final item = LogItem(foodId: 'rice', name: 'Rice', amount: 150, nutrients: rice.nutrients.scaled(100, 150));
      expect(item.toJson(), {'foodId': 'rice', 'name': 'Rice', 'amount': 150.0});
      expect(const LogItem(name: 'Sandwich', nutrients: Nutrients(calories: 450)).toJson(), {'name': 'Sandwich', 'calories': 450.0});
    });

    test('"ate as planned" and skip send no items', () {
      const d = LogDraft(date: '2026-12-17', status: LogStatus.eaten, planMealId: 'm1', asPlanned: true, name: 'Lunch');
      expect(d.toJson(), {'date': '2026-12-17', 'status': 'eaten', 'planMealId': 'm1', 'asPlanned': true, 'name': 'Lunch'});
      expect(const LogDraft(date: 'x', status: LogStatus.skipped, name: 'L').toJson().containsKey('items'), isFalse);
    });

    test('dashboard JSON', () {
      final d = Dashboard.fromJson({
        'weight': {'currentKg': 83.2, 'source': 'body-report', 'targetKg': 78},
        'targets': {'calories': 2260, 'proteinG': 137, 'carbsG': 245, 'fatG': 63},
        'planned': {'calories': 1500, 'proteinG': 0, 'carbsG': 0, 'fatG': 0, 'incompleteItems': 0},
        'consumed': {'calories': 420, 'proteinG': 20, 'carbsG': 50, 'fatG': 10, 'incompleteItems': 1},
        'remainingCalories': 1840,
        'water': {'totalMl': 750, 'goalMl': null},
        'meals': {'planned': 3, 'eaten': 1, 'eatenPlanned': 1, 'skipped': 1, 'later': 0},
        'upcomingMeal': {'id': 'm3', 'name': 'Dinner', 'time': '19:30'},
        'latestBody': null,
      });
      expect(d.upcoming!.time, '19:30');
      expect(d.consumed.incompleteItems, 1);
      expect(d.waterGoalMl, isNull);
    });
  });

  testWidgets('dashboard shows recorded values, planned separately, and asks with the local day/time', (tester) async {
    final tracking = FakeTracking(
      dash: const Dashboard(
        weightKg: 83.2,
        weightSource: 'body-report',
        targetWeightKg: 78,
        targets: Nutrients(calories: 2260),
        planned: Totals(calories: 1500),
        consumed: Totals(calories: 420, proteinG: 20, carbsG: 50, fatG: 10, incompleteItems: 1),
        remainingCalories: 1840,
        waterMl: 750,
        waterGoalMl: 2000,
        plannedMeals: 3,
        eatenPlanned: 1,
        eaten: 1,
        skipped: 1,
        later: 0,
        upcoming: (id: 'm3', name: 'Dinner', time: '19:30'),
        latestBody: (id: 'r1', visitDate: '2026-11-20', weight: 83.2, bodyFatPercent: 28.0, muscle: 33.0),
      ),
    );
    await openApp(tester, tracking);
    expect(tracking.calls.first, 'dashboard:$fixedDay:12:00');
    expect(find.text('Eaten 420 kcal · 1,840 kcal left'), findsOneWidget);
    expect(find.byKey(const Key('incompleteNote')), findsOneWidget);
    expect(find.textContaining('Your plan for today: 1,500 kcal (planned, not eaten)'), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);
    expect(find.text('750 / 2,000 ml'), findsOneWidget);
    expect(find.text('Weight (latest report)'), findsOneWidget);
    expect(find.byKey(const Key('upcomingMeal')), findsOneWidget);
    expect(find.byKey(const Key('latestBody')), findsOneWidget);
    expect(find.textContaining('Meals recorded as eaten: 1, skipped: 1.'), findsOneWidget);
  });

  testWidgets('schedule: ate as planned, skip, and undo', (tester) async {
    final tracking = FakeTracking();
    await openApp(tester, tracking, plans: FakePlans([plan('p1', active: true)]));
    await tapKey(tester, 'openSchedule');

    await tapKey(tester, 'ate_m1');
    expect(tracking.drafts.last.toJson(), containsPair('asPlanned', true));
    expect(find.byKey(const Key('status_m1')), findsOneWidget);
    expect(find.text('Eaten'), findsOneWidget);

    await tapKey(tester, 'skip_m2');
    expect(tracking.drafts.last.status, LogStatus.skipped);
    expect(find.text('Skipped'), findsOneWidget);

    await tapKey(tester, 'undo_m1');
    expect(find.byKey(const Key('ate_m1')), findsOneWidget);
  });

  testWidgets('log a meal from the food database with a typed item and save it as a meal', (tester) async {
    final tracking = FakeTracking(foods: [rice]);
    await openApp(tester, tracking);
    await tapKey(tester, 'openSchedule');
    await tapKey(tester, 'logExtraMeal');

    await tester.enterText(find.byKey(const Key('logName')), 'Late lunch');
    await tapKey(tester, 'addFromDb');
    await tester.enterText(find.byKey(const Key('foodSearch')), 'rice');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tapKey(tester, 'food_rice');
    await tester.enterText(find.byKey(const Key('foodAmount')), '150');
    await tester.pumpAndSettle();
    expect(find.text('195 kcal · Protein 4.1 g · Carbs 42.3 g · Fat 0.5 g'), findsOneWidget);
    await tapKey(tester, 'addFoodConfirm');

    await tapKey(tester, 'addManualItem');
    await tester.enterText(find.byKey(const Key('manualName')), 'Salad');
    await tester.enterText(find.byKey(const Key('nKcal')), '80');
    await tapKey(tester, 'manualAdd');
    expect(find.byKey(const Key('incompleteNote')), findsOneWidget);
    expect(find.text('275 kcal · Protein 4.1 g · Carbs 42.3 g · Fat 0.5 g'), findsOneWidget);

    await tapKey(tester, 'saveAsMeal');
    await tapKey(tester, 'saveLog');

    final d = tracking.drafts.single;
    expect(d.status, LogStatus.eaten);
    expect(d.planMealId, isNull);
    expect(d.date, fixedDay);
    expect([for (final i in d.items) i.toJson()], [
      {'foodId': 'rice', 'name': 'Rice, white, cooked', 'amount': 150.0},
      {'name': 'Salad', 'calories': 80.0},
    ]);
    expect(tracking.saved.single.name, 'Late lunch');
    expect(find.byKey(const Key('extra_log0')), findsOneWidget);
  });

  testWidgets('custom food is created and then picked', (tester) async {
    final tracking = FakeTracking();
    await openApp(tester, tracking);
    await tapKey(tester, 'openSchedule');
    await tapKey(tester, 'logExtraMeal');
    await tapKey(tester, 'addFromDb');
    expect(find.byKey(const Key('noFoods')), findsOneWidget);
    await tapKey(tester, 'addCustomFood');
    await tester.enterText(find.byKey(const Key('customName')), 'Protein bar');
    await tester.enterText(find.byKey(const Key('customServing')), '1');
    await tester.enterText(find.byKey(const Key('nKcal')), '210');
    await tapKey(tester, 'saveCustomFood');
    expect(find.byKey(const Key('foodAmount')), findsOneWidget);
    expect(tracking.foods.single.servingUnit, 'g');
  });

  testWidgets('food search in Arabic shows Arabic names', (tester) async {
    final tracking = FakeTracking(foods: [rice]);
    await openApp(tester, tracking, locale: 'ar');
    await tapKey(tester, 'openSchedule');
    await tapKey(tester, 'logExtraMeal');
    await tapKey(tester, 'addFromDb');
    expect(find.text('أرز أبيض مطبوخ'), findsOneWidget);
    expect(find.byTooltip('غير موثّق'), findsOneWidget);
  });

  testWidgets('water: quick add, custom amount, goal set and cleared, history range', (tester) async {
    final tracking = FakeTracking();
    await openApp(tester, tracking);
    await tapKey(tester, 'openWater');
    expect(find.text('No daily goal set'), findsOneWidget);

    await tapKey(tester, 'add250');
    await tapKey(tester, 'addCustomWater');
    await tester.enterText(find.byKey(const Key('mlField')), '330');
    await tapKey(tester, 'mlOk');
    expect(find.text('580 ml'), findsWidgets);

    await tapKey(tester, 'setGoal');
    await tester.enterText(find.byKey(const Key('mlField')), '100');
    await tapKey(tester, 'mlOk');
    expect(tracking.goal, isNull, reason: 'below the 250 ml minimum');
    await tester.enterText(find.byKey(const Key('mlField')), '2500');
    await tapKey(tester, 'mlOk');
    expect(tracking.goal, 2500);
    expect(find.text('Your goal: 2,500 ml'), findsOneWidget);

    await tapKey(tester, 'setGoal');
    await tapKey(tester, 'clearGoal');
    expect(tracking.goal, isNull);

    await tester.tap(find.text('30 days'));
    await tester.pumpAndSettle();
    expect(tracking.calls.where((c) => c.startsWith('history:')).last, 'history:2026-11-18:$fixedDay');
    expect(find.byKey(const Key('waterChart')), findsOneWidget);
  });

  testWidgets('no active plan: extra meals can still be logged', (tester) async {
    await openApp(tester, FakeTracking(), plans: FakePlans([plan('p1')]));
    await tapKey(tester, 'openSchedule');
    expect(find.byKey(const Key('noActivePlan')), findsOneWidget);
    expect(find.byKey(const Key('logExtraMeal')), findsOneWidget);
  });

  testWidgets('bottom tabs and side drawer navigate between sections', (tester) async {
    await openApp(tester, FakeTracking());
    await tester.tap(find.byKey(const Key('tab_water')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('add250')), findsOneWidget);
    await tester.tap(find.byKey(const Key('openMenu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nav_progress')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('addMeasurement')), findsOneWidget);
    await tester.tap(find.byKey(const Key('tab_home')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('calorieTarget')), findsOneWidget);
  });
}
